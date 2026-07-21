"""
tests/test_settings.py
========================
Tests the environment/config loading contract: settings must fail loudly
if PIPELINE_ENV is missing (never silently default to prod), and must
correctly resolve table configs from tables.yml.
"""
import os

import pytest

from ingestion.config import settings as settings_module


@pytest.fixture(autouse=True)
def _clear_settings_cache():
    """get_settings()/get_tables_config() are lru_cache'd — reset between tests."""
    settings_module.get_settings.cache_clear()
    settings_module.get_tables_config.cache_clear()
    yield
    settings_module.get_settings.cache_clear()
    settings_module.get_tables_config.cache_clear()


def test_missing_pipeline_env_raises(monkeypatch):
    monkeypatch.delenv("PIPELINE_ENV", raising=False)
    with pytest.raises(EnvironmentError):
        settings_module.get_settings()


def test_settings_resolve_from_tables_yml(monkeypatch):
    monkeypatch.setenv("PIPELINE_ENV", "dev")
    monkeypatch.delenv("GCP_PROJECT", raising=False)
    result = settings_module.get_settings()
    assert result.env == "dev"
    assert result.gcp_project  # resolved from tables.yml environments.dev.bq_project


def test_env_var_overrides_yaml_default(monkeypatch):
    monkeypatch.setenv("PIPELINE_ENV", "dev")
    monkeypatch.setenv("GCP_PROJECT", "explicit-override-project")
    result = settings_module.get_settings()
    assert result.gcp_project == "explicit-override-project"


def test_get_table_config_known_table():
    cfg = settings_module.get_table_config("orders")
    assert cfg["extraction_mode"] == "incremental"
    assert cfg["watermark_column"] == "updated_at"


def test_get_table_config_unknown_table_raises():
    with pytest.raises(KeyError):
        settings_module.get_table_config("not_a_real_table")
