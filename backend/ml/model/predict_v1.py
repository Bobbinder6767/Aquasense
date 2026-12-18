"""Inference helper for AquaSense Groundwater Level Forecasting (Version 1)."""

from __future__ import annotations

from typing import Any

import joblib
import pandas as pd

try:
    from .config import (
        MODEL_ARTIFACT_PATH,
        PREPROCESSOR_ARTIFACT_PATH,
        SELECTED_FEATURES,
    )
except ImportError:
    from config import (
        MODEL_ARTIFACT_PATH,
        PREPROCESSOR_ARTIFACT_PATH,
        SELECTED_FEATURES,
    )


def load_v1_artifacts() -> tuple[Any, Any]:
    """Load the saved V1 preprocessing pipeline and trained model."""
    preprocessor = joblib.load(PREPROCESSOR_ARTIFACT_PATH)
    model = joblib.load(MODEL_ARTIFACT_PATH)
    return preprocessor, model


def predict_groundwater_level(records: pd.DataFrame | list[dict[str, Any]]) -> list[float]:
    """Predict groundwater_level_mean_m (m bgl) from V1 input features."""
    df = pd.DataFrame(records) if not isinstance(records, pd.DataFrame) else records.copy()
    missing = [col for col in SELECTED_FEATURES if col not in df.columns]
    if missing:
        raise ValueError(f"Missing required input features: {missing}")

    preprocessor, model = load_v1_artifacts()
    transformed = preprocessor.transform(df[SELECTED_FEATURES])
    preds = model.predict(transformed)
    return [round(float(val), 4) for val in preds]
