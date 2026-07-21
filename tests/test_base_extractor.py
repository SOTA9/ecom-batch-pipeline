"""
tests/test_base_extractor.py
==============================
Pure unit tests for BaseExtractor's metadata/hash logic — no GCP
credentials or network calls required, so this runs in CI on every PR.
"""
from datetime import datetime, timezone

import pandas as pd
import pytest

from ingestion.extractors.base_extractor import BaseExtractor


class _DummyExtractor(BaseExtractor):
    """Concrete subclass for testing the abstract base's shared logic."""

    def extract(self, since_watermark):
        raise NotImplementedError("not needed for these unit tests")


@pytest.fixture
def extractor():
    return _DummyExtractor(table_name="orders", table_cfg={"watermark_column": "updated_at"})


def test_row_hash_is_deterministic(extractor):
    df = pd.DataFrame({"id": [1, 2], "status": ["PENDING", "SHIPPED"]})
    hash1 = extractor.compute_row_hash(df)
    hash2 = extractor.compute_row_hash(df)
    assert list(hash1) == list(hash2)


def test_row_hash_differs_for_different_data(extractor):
    df_a = pd.DataFrame({"id": [1], "status": ["PENDING"]})
    df_b = pd.DataFrame({"id": [1], "status": ["SHIPPED"]})
    assert extractor.compute_row_hash(df_a).iloc[0] != extractor.compute_row_hash(df_b).iloc[0]


def test_row_hash_excludes_metadata_columns(extractor):
    """
    Two rows with identical business data but different metadata (e.g.
    different _batch_id from a retried extraction) must hash identically —
    otherwise Bronze-level change detection would falsely flag every retry
    as a "changed" row.
    """
    df_a = pd.DataFrame({"id": [1], "status": ["PENDING"], "_batch_id": ["batch_1"]})
    df_b = pd.DataFrame({"id": [1], "status": ["PENDING"], "_batch_id": ["batch_2"]})
    assert extractor.compute_row_hash(df_a).iloc[0] == extractor.compute_row_hash(df_b).iloc[0]


def test_add_metadata_stamps_required_columns(extractor):
    df = pd.DataFrame({"id": [1], "status": ["PENDING"]})
    result = extractor.add_metadata(df)
    for col in ["_extracted_at", "_ingested_at", "_ingested_date", "_source_file", "_batch_id", "_row_hash"]:
        assert col in result.columns

    assert result["_batch_id"].iloc[0] == extractor.batch_id


def test_get_max_watermark_returns_none_for_empty_df(extractor):
    df = pd.DataFrame(columns=["id", "updated_at"])
    assert extractor.get_max_watermark(df) is None


def test_get_max_watermark_returns_max_value(extractor):
    df = pd.DataFrame({
        "id": [1, 2],
        "updated_at": [
            datetime(2025, 1, 1, tzinfo=timezone.utc),
            datetime(2025, 6, 1, tzinfo=timezone.utc),
        ],
    })
    result = extractor.get_max_watermark(df)
    assert result.year == 2025 and result.month == 6


def test_get_max_watermark_returns_none_without_watermark_column():
    extractor_no_wm = _DummyExtractor(table_name="product_categories", table_cfg={"watermark_column": None})
    df = pd.DataFrame({"id": [1]})
    assert extractor_no_wm.get_max_watermark(df) is None
