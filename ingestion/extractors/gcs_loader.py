"""
Lands extracted DataFrames to GCS as partitioned Parquet, then loads them
into the corresponding BigQuery Bronze table.

Cost / storage optimization:
  - Parquet + Snappy compression reduces storage and speeds up loading into
    BigQuery.
  - Keeping Parquet files in GCS also allows optional external-table queries
    if needed, although this pipeline uses internal BigQuery tables.
  - GCS objects are partitioned by `dt=YYYY-MM-DD` (Hive-style), which lets
    BigQuery load jobs and any external table use partition pruning on the
    lake itself, not just in BigQuery.
  - Bronze BigQuery table is partitioned by `_ingested_date` and clustered by
    primary key, keeps daily incremental loads cheap to query for
    diagnostics without a full table scan.

Idempotency:
  - GCS object names embed the batch_id (uuid), so re-running an extraction
    never overwrites or collides with a prior run's file.
  - The BigQuery load uses WRITE_APPEND, which is safe here because Bronze is
    an append-only audit layer by design (see docs/architecture.md). True
    dedup happens in Silver via ROW_NUMBER on (natural_key, watermark_col).
  - If a load job fails partway, the watermark is never advanced (see
    watermark_manager.py), so the next run re-extracts and re-lands the same
    window — at-least-once semantics, deduplicated downstream.
"""
from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

import pandas as pd
from google.cloud import bigquery, storage

from ingestion.config.settings import get_settings

logger = logging.getLogger(__name__)


class GCSBronzeLoader:
    def __init__(
        self,
        storage_client: Optional[storage.Client] = None,
        bq_client: Optional[bigquery.Client] = None,
    ):
        self.settings = get_settings()
        self.storage_client = storage_client or storage.Client(project=self.settings.gcp_project)
        self.bq_client = bq_client or bigquery.Client(project=self.settings.gcp_project)

    def write_parquet_to_gcs(
        self, df: pd.DataFrame, gcs_path_prefix: str, batch_id: str
    ) -> str:
        if df.empty:
            logger.info(f"No rows to land for prefix={gcs_path_prefix}; skipping GCS write")
            return ""

        dt = datetime.now(timezone.utc).date().isoformat()
        object_path = f"{gcs_path_prefix}/dt={dt}/{batch_id}.parquet"
        gcs_uri = f"gs://{self.settings.gcs_bucket_raw}/{object_path}"

        df.to_parquet(gcs_uri, engine="pyarrow", index=False, compression="snappy")
        logger.info(f"Landed {len(df)} rows -> {gcs_uri}")
        return gcs_uri

    def load_gcs_to_bronze(
        self, gcs_uri: str, target_table: str, partition_field: str = "_ingested_date"
    ) -> int:
        """
        Loads a single landed Parquet file into its Bronze BigQuery table.
        WRITE_APPEND + PERMISSIVE-style tolerant schema handling:
        `schema_update_options` allows new nullable fields to appear over time
        (source schema drift) without failing the load.
        """
        if not gcs_uri:
            return 0

        job_config = bigquery.LoadJobConfig(
            source_format=bigquery.SourceFormat.PARQUET,
            write_disposition=bigquery.WriteDisposition.WRITE_APPEND,
            schema_update_options=[
                bigquery.SchemaUpdateOption.ALLOW_FIELD_ADDITION,
            ],
            time_partitioning=bigquery.TimePartitioning(
                type_=bigquery.TimePartitioningType.DAY, field=partition_field
            ),
        )
        full_table_id = f"{self.settings.gcp_project}.{target_table}"
        load_job = self.bq_client.load_table_from_uri(
            gcs_uri, full_table_id, job_config=job_config
        )
        load_job.result()  # blocks until load completes or raises
        logger.info(
            f"Loaded {load_job.output_rows} rows into {full_table_id} "
            f"(job_id={load_job.job_id}, bytes_processed={load_job.output_bytes})"
        )
        return load_job.output_rows or 0

    def archive_old_bronze_files(self, gcs_path_prefix: str, retention_days: int = 90) -> None:
        """
        Moves Bronze GCS objects older than retention_days from the hot
        (Standard) bucket to the Coldline archive bucket. Intended to run as
        a periodic maintenance task, not on every DAG run.
        """
        from datetime import timedelta

        cutoff = datetime.now(timezone.utc) - timedelta(days=retention_days)
        src_bucket = self.storage_client.bucket(self.settings.gcs_bucket_raw)
        dst_bucket = self.storage_client.bucket(self.settings.gcs_bucket_archive)

        moved = 0
        for blob in src_bucket.list_blobs(prefix=gcs_path_prefix):
            if blob.time_created and blob.time_created < cutoff:
                src_bucket.copy_blob(blob, dst_bucket, blob.name)
                blob.delete()
                moved += 1
        logger.info(f"Archived {moved} objects under {gcs_path_prefix} older than {retention_days}d")
