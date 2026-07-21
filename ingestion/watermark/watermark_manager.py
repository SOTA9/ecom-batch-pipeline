"""
Manages the BigQuery watermark control table that makes incremental batch
extraction idempotent and resumable.

"""
from __future__ import annotations

import logging
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Optional

from google.cloud import bigquery

from ingestion.config.settings import get_settings

logger = logging.getLogger(__name__)

WATERMARK_DDL = """
CREATE TABLE IF NOT EXISTS `{project}.{watermark_table}` (
    table_name      STRING NOT NULL,
    watermark_col   STRING,
    last_watermark  TIMESTAMP,
    last_batch_id   STRING,
    last_run_at     TIMESTAMP,
    rows_extracted  INT64,
    status          STRING   -- SUCCESS | FAILED | RUNNING
)
"""


@dataclass(frozen=True)
class Watermark:
    table_name: str
    last_watermark: Optional[datetime]
    status: str


class WatermarkManager:
    def __init__(self, client: Optional[bigquery.Client] = None):
        self.settings = get_settings()
        self.client = client or bigquery.Client(project=self.settings.gcp_project)

    def ensure_table(self) -> None:
        ddl = WATERMARK_DDL.format(
            project=self.settings.gcp_project,
            watermark_table=self.settings.watermark_table,
        )
        self.client.query(ddl).result()

    def get_watermark(self, table_name: str, default_lookback_days: int = 3650) -> Watermark:
        """Returns last successful watermark, or a far-past default for first run."""
        query = f"""
            SELECT last_watermark, status
            FROM `{self.settings.gcp_project}.{self.settings.watermark_table}`
            WHERE table_name = @table_name AND status = 'SUCCESS'
            ORDER BY last_run_at DESC
            LIMIT 1
        """
        job = self.client.query(
            query,
            job_config=bigquery.QueryJobConfig(
                query_parameters=[
                    bigquery.ScalarQueryParameter("table_name", "STRING", table_name)
                ]
            ),
        )
        rows = list(job.result())
        if not rows:
            # First-ever run: full historical backfill window.
            from datetime import timedelta

            default_ts = datetime.now(timezone.utc) - timedelta(days=default_lookback_days)
            logger.info(f"No prior watermark for {table_name}; defaulting to {default_ts}")
            return Watermark(table_name=table_name, last_watermark=default_ts, status="NONE")

        return Watermark(
            table_name=table_name, last_watermark=rows[0].last_watermark, status=rows[0].status
        )

    def mark_running(self, table_name: str, batch_id: str) -> None:
        self._upsert(table_name, batch_id=batch_id, status="RUNNING")

    def mark_success(
        self, table_name: str, batch_id: str, new_watermark: datetime, rows_extracted: int
    ) -> None:
        self._upsert(
            table_name,
            batch_id=batch_id,
            status="SUCCESS",
            new_watermark=new_watermark,
            rows_extracted=rows_extracted,
        )

    def mark_failed(self, table_name: str, batch_id: str) -> None:
        self._upsert(table_name, batch_id=batch_id, status="FAILED")

    def _upsert(
        self,
        table_name: str,
        batch_id: str,
        status: str,
        new_watermark: Optional[datetime] = None,
        rows_extracted: Optional[int] = None,
    ) -> None:
        """
        MERGE, not INSERT re-running the same task_id for the same table
        overwrites the control row instead of appending duplicate rows.
        This is the core idempotency mechanism for the control table itself.
        """
        query = f"""
            MERGE `{self.settings.gcp_project}.{self.settings.watermark_table}` T
            USING (SELECT @table_name AS table_name) S
            ON T.table_name = S.table_name
            WHEN MATCHED THEN UPDATE SET
                last_batch_id  = @batch_id,
                last_run_at    = CURRENT_TIMESTAMP(),
                status         = @status
                {", last_watermark = @new_watermark" if new_watermark else ""}
                {", rows_extracted = @rows_extracted" if rows_extracted is not None else ""}
            WHEN NOT MATCHED THEN
              INSERT (table_name, last_batch_id, last_run_at, status, last_watermark, rows_extracted)
              VALUES (@table_name, @batch_id, CURRENT_TIMESTAMP(), @status, @new_watermark, @rows_extracted)
        """
        params = [
            bigquery.ScalarQueryParameter("table_name", "STRING", table_name),
            bigquery.ScalarQueryParameter("batch_id", "STRING", batch_id),
            bigquery.ScalarQueryParameter("status", "STRING", status),
            bigquery.ScalarQueryParameter("new_watermark", "TIMESTAMP", new_watermark),
            bigquery.ScalarQueryParameter("rows_extracted", "INT64", rows_extracted),
        ]
        self.client.query(
            query, job_config=bigquery.QueryJobConfig(query_parameters=params)
        ).result()
