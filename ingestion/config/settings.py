"""
Central configuration loader. STRICT NO-HARDCODED-VALUES POLICY:
every environment-specific value comes from either an environment variable
(injected by CI/Composer) or from tables.yml.
"""
from __future__ import annotations

import os
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

import yaml

CONFIG_DIR = Path(__file__).parent
TABLES_YML_PATH = CONFIG_DIR / "tables.yml"


def _require_env(name: str) -> str:
    value = os.environ.get(name)
    if not value:
        raise EnvironmentError(
            f"Required environment variable '{name}' is not set. "
            f"This pipeline never hardcodes environment/project values."
        )
    return value


@dataclass(frozen=True)
class RuntimeSettings:
    env: str                  # dev | staging | prod
    gcp_project: str
    bq_location: str
    gcs_bucket_raw: str
    gcs_bucket_archive: str
    watermark_table: str      # fully qualified: raw_ecommerce.pipeline_watermarks
    dq_log_table: str         # fully qualified: analytics_ecommerce.data_quality_log
    max_extract_retries: int
    lookback_days_late_arrival: int


@lru_cache(maxsize=1)
def get_settings() -> RuntimeSettings:
    env = _require_env("PIPELINE_ENV")
    with open(TABLES_YML_PATH) as f:
        cfg = yaml.safe_load(f)

    env_cfg = cfg["environments"].get(env)
    if env_cfg is None:
        raise ValueError(f"No environment block for '{env}' in tables.yml")

    return RuntimeSettings(
        env=env,
        gcp_project=os.environ.get("GCP_PROJECT", env_cfg["bq_project"]),
        bq_location=os.environ.get("BQ_LOCATION", "US"),
        gcs_bucket_raw=os.environ.get("GCS_BUCKET_RAW", env_cfg["gcs_bucket_raw"]),
        gcs_bucket_archive=os.environ.get(
            "GCS_BUCKET_ARCHIVE", env_cfg["gcs_bucket_archive"]
        ),
        watermark_table=os.environ.get(
            "WATERMARK_TABLE", "raw_ecommerce.pipeline_watermarks"
        ),
        dq_log_table=os.environ.get(
            "DQ_LOG_TABLE", "analytics_ecommerce.data_quality_log"
        ),
        max_extract_retries=int(os.environ.get("MAX_EXTRACT_RETRIES", "3")),
        lookback_days_late_arrival=int(
            os.environ.get("LOOKBACK_DAYS_LATE_ARRIVAL", "3")
        ),
    )


@lru_cache(maxsize=1)
def get_tables_config() -> dict:
    with open(TABLES_YML_PATH) as f:
        return yaml.safe_load(f)


def get_table_config(table_name: str) -> dict:
    cfg = get_tables_config()
    try:
        return cfg["tables"][table_name]
    except KeyError as e:
        raise KeyError(f"Table '{table_name}' not declared in tables.yml") from e
