"""
Abstract contract every source extractor must implement. Keeping this
abstract layer is what lets tables.yml drive new tables without new Python
classes for the common JDBC case (see postgres_extractor.py), while still
allowing bespoke extractors (API, SFTP, SAP, etc.) to plug into the same
watermark + GCS-landing + Bronze-load pipeline.
"""
from __future__ import annotations

import abc
import hashlib
import logging
import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Optional

import pandas as pd

logger = logging.getLogger(__name__)


@dataclass
class ExtractionResult:
    table_name: str
    batch_id: str
    rows_extracted: int
    gcs_path: Optional[str]
    max_watermark_value: Optional[datetime]
    extracted_at: datetime


class BaseExtractor(abc.ABC):
    """
    Contract:
      1. extract()        -> pulls rows strictly greater than the last watermark
      2. add_metadata()   -> stamps pipeline/audit columns (never mutates source data)
      3. compute_row_hash() -> stable hash for Bronze-level dedup diagnostics
    """

    def __init__(self, table_name: str, table_cfg: dict):
        self.table_name = table_name
        self.table_cfg = table_cfg
        self.batch_id = f"{table_name}_{uuid.uuid4().hex[:12]}"

    @abc.abstractmethod
    def extract(self, since_watermark: Optional[datetime]) -> pd.DataFrame:
        """Return a DataFrame of new/changed rows since the watermark (exclusive)."""
        raise NotImplementedError

    def add_metadata(self, df: pd.DataFrame) -> pd.DataFrame:
        now = datetime.now(timezone.utc)
        df = df.copy()
        df["_extracted_at"] = now
        df["_ingested_at"] = now
        df["_ingested_date"] = now.date().isoformat()
        df["_source_file"] = self.batch_id
        df["_batch_id"] = self.batch_id
        df["_row_hash"] = self.compute_row_hash(df)
        return df

    @staticmethod
    def compute_row_hash(df: pd.DataFrame) -> pd.Series:
        """
        MD5 of all business columns (excludes the metadata columns themselves).
        Used downstream for cheap change detection and audit reconciliation
        NOT used for primary dedup (that's ROW_NUMBER on natural key + watermark
        column in Silver, which is authoritative).
        """
        business_cols = [c for c in df.columns if not c.startswith("_")]
        return df[business_cols].astype(str).agg("|".join, axis=1).apply(
            lambda s: hashlib.md5(s.encode("utf-8")).hexdigest()
        )

    def get_max_watermark(self, df: pd.DataFrame) -> Optional[datetime]:
        wm_col = self.table_cfg.get("watermark_column")
        if not wm_col or df.empty:
            return None
        return pd.to_datetime(df[wm_col]).max().to_pydatetime()
