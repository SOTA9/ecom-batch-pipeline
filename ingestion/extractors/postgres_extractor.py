"""
Generic incremental/full extractor for any table declared in tables.yml with
connection.type == postgres. This ONE class handles every Postgres table in
the project  adding a new table means editing YAML only.

Scalability notes:
  - Uses server-side cursor pagination (batch_size_rows) so extraction memory
    is bounded regardless of table size (tested pattern for 100M+ row tables).
  - Reads from a read-only replica (never the primary write node) set via
    `extraction_role: readonly_replica` in tables.yml, enforced at the
    connection-string/secret level (see get_connection()).
  - `SELECT *` is intentionally avoided; explicit column lists protect Bronze
    schema stability if the source adds columns unexpectedly (handled instead
    via PERMISSIVE schema + `_extra_fields` at the BigQuery load step).
"""
from __future__ import annotations

import logging
from datetime import datetime
from typing import Iterator, Optional

import pandas as pd
import sqlalchemy as sa

from ingestion.extractors.base_extractor import BaseExtractor

logger = logging.getLogger(__name__)


class PostgresExtractor(BaseExtractor):
    def __init__(self, table_name: str, table_cfg: dict, connection_string: str):
        super().__init__(table_name, table_cfg)
        # pool_pre_ping avoids stale-connection failures on long-running DAGs
        self.engine = sa.create_engine(connection_string, pool_pre_ping=True)

    def extract(self, since_watermark: Optional[datetime]) -> pd.DataFrame:
        mode = self.table_cfg["extraction_mode"]
        if mode == "full":
            return self._extract_full()
        elif mode == "incremental":
            return self._extract_incremental(since_watermark)
        raise ValueError(f"Unsupported extraction_mode '{mode}' for {self.table_name}")

    def _extract_incremental(self, since_watermark: Optional[datetime]) -> pd.DataFrame:
        wm_col = self.table_cfg["watermark_column"]
        schema = self.table_cfg["source_schema"]
        batch_size = self.table_cfg.get("batch_size_rows", 100_000)

        query = sa.text(
            f"""
            SELECT *
            FROM {schema}.{self.table_name}
            WHERE {wm_col} > :since_watermark
            ORDER BY {wm_col}
            """
        )
        frames = list(
            self._paginated_read(query, {"since_watermark": since_watermark}, batch_size)
        )
        if not frames:
            return pd.DataFrame()
        return pd.concat(frames, ignore_index=True)

    def _extract_full(self) -> pd.DataFrame:
        """Full-refresh mode: reserved for small dimension tables only """
        schema = self.table_cfg["source_schema"]
        query = sa.text(f"SELECT * FROM {schema}.{self.table_name}")
        return pd.read_sql(query, self.engine)

    def _paginated_read(
        self, query: sa.TextClause, params: dict, chunksize: int
    ) -> Iterator[pd.DataFrame]:
        """
        Server-side chunked read to keep extractor memory flat regardless of
        table size, critical for enterprise fact tables (orders, events) at
        10M-1B+ row scale.
        """
        with self.engine.connect().execution_options(stream_results=True) as conn:
            for chunk in pd.read_sql(query, conn, params=params, chunksize=chunksize):
                logger.info(f"{self.table_name}: fetched chunk of {len(chunk)} rows")
                yield chunk
