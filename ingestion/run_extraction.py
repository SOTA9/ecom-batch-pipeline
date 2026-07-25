"""
CLI entrypoint called once per table by the Airflow DAG
(orchestration/dags/ecom_bronze_ingestion.py). Encapsulates the full,
idempotent extract -> land -> load -> advance-watermark sequence for a
single table declared in tables.yml.

Usage (also how Airflow's PythonOperator invokes it):
    python -m ingestion.run_extraction --table orders

Idempotency guarantee end-to-end:
    1. Read last SUCCESS watermark (never a RUNNING/FAILED one).
    2. Mark row as RUNNING (visible in monitoring during execution).
    3. Extract strictly-greater-than-watermark rows.
    4. Land to GCS with a unique batch_id in the filename.
    5. Load (APPEND) into Bronze.
    6. ONLY THEN advance the watermark to MAX(watermark_col) of this batch.
    Any failure before step 6 leaves the watermark untouched, so a retry
    re-does the same window without gaps or double-advancement. Duplicate
    Bronze rows from a retried-but-partially-succeeded run are tolerated by
    design (Bronze is append-only) and cleaned up by Silver's ROW_NUMBER
    dedup — see dbt/models/staging/stg_orders.sql.
"""
from __future__ import annotations

import argparse
import logging
import sys

from google.cloud import secretmanager

from ingestion.config.settings import get_settings, get_table_config
from ingestion.extractors.gcs_loader import GCSBronzeLoader
from ingestion.extractors.postgres_extractor import PostgresExtractor
from ingestion.watermark.watermark_manager import WatermarkManager

logging.basicConfig(
    level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s | %(message)s"
)
logger = logging.getLogger(__name__)


def _resolve_connection_string(secret_name: str) -> str:
    client = secretmanager.SecretManagerServiceClient()
    response = client.access_secret_version(name=secret_name)
    return response.payload.data.decode("UTF-8")


def run_table_extraction(table_name: str) -> dict:
    settings = get_settings()
    table_cfg = get_table_config(table_name)

    wm_manager = WatermarkManager()
    wm_manager.ensure_table()
    loader = GCSBronzeLoader()

    watermark = wm_manager.get_watermark(table_name)
    logger.info(f"[{table_name}] extracting since watermark={watermark.last_watermark}")

    # Extractor selection (Postgres Extractor)
    # Env-scoped secret name, matching infrastructure/secrets.tf
    # ("ecom-pg-conn-dev" / "ecom-pg-conn-prod"). Previously hardcoded to
    # "prod-pg-conn" here regardless of settings.env, which would have
    # pointed dev extraction at a secret name that only exists (correctly
    # named) in prod.
    conn_string = _resolve_connection_string(
        f"projects/{settings.gcp_project}/secrets/ecom-pg-conn-{settings.env}/versions/latest"
    )
    extractor = PostgresExtractor(table_name, table_cfg, conn_string)

    batch_id = extractor.batch_id
    wm_manager.mark_running(table_name, batch_id)

    try:
        df = extractor.extract(since_watermark=watermark.last_watermark)
        rows_extracted = len(df)

        if rows_extracted == 0:
            logger.info(f"[{table_name}] no new rows since last watermark; nothing to load")
            wm_manager.mark_success(
                table_name,
                batch_id,
                new_watermark=watermark.last_watermark,
                rows_extracted=0,
            )
            return {"table": table_name, "rows_extracted": 0, "status": "SUCCESS_NOOP"}

        df = extractor.add_metadata(df)
        gcs_uri = loader.write_parquet_to_gcs(df, table_cfg["gcs_path_prefix"], batch_id)
        loaded_rows = loader.load_gcs_to_bronze(gcs_uri, table_cfg["target_bronze_table"])

        max_watermark = extractor.get_max_watermark(df) or watermark.last_watermark
        wm_manager.mark_success(table_name, batch_id, max_watermark, loaded_rows)

        logger.info(
            f"[{table_name}] SUCCESS rows={loaded_rows} new_watermark={max_watermark}"
        )
        return {"table": table_name, "rows_extracted": loaded_rows, "status": "SUCCESS"}

    except Exception:
        wm_manager.mark_failed(table_name, batch_id)
        logger.exception(f"[{table_name}] extraction FAILED, watermark not advanced")
        raise


def main() -> None:
    parser = argparse.ArgumentParser(description="Run batch extraction for one table")
    parser.add_argument("--table", required=True, help="Table name as declared in tables.yml")
    args = parser.parse_args()

    result = run_table_extraction(args.table)
    logger.info(f"Result: {result}")
    if result["status"] not in ("SUCCESS", "SUCCESS_NOOP"):
        sys.exit(1)


if __name__ == "__main__":
    main()
