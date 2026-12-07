"""Shared pytest fixtures."""

import pytest


@pytest.fixture(autouse=True)
def _isolate_model_artifacts(tmp_path, monkeypatch):
    """Keep tests from overwriting the committed model artifacts.

    ``preprocess()`` saves the fitted scaler to ``models/scaler.joblib``.
    Run on the synthetic fixtures, it replaced the real scaler (fit on the
    full dataset, matching ``model_metadata.json``) with one fit on 400 rows.
    """
    import phubb_free.model.preprocessing as preprocessing

    models_dir = tmp_path / "models"
    monkeypatch.setattr(preprocessing, "MODELS_DIR", models_dir)
    monkeypatch.setattr(preprocessing, "SCALER_FILE", models_dir / "scaler.joblib")
