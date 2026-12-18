"""Inference helper for AquaSense Groundwater Level Forecasting (Version 1)."""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any

import joblib
import pandas as pd

try:
    from .config import (
        CALIBRATION_ARTIFACT_PATH,
        MODEL_ARTIFACT_PATH,
        PREPROCESSOR_ARTIFACT_PATH,
        SELECTED_FEATURES,
    )
except ImportError:
    from config import (
        CALIBRATION_ARTIFACT_PATH,
        MODEL_ARTIFACT_PATH,
        PREPROCESSOR_ARTIFACT_PATH,
        SELECTED_FEATURES,
    )

_UNSET = object()
DEFAULT_INTERVAL_DISCLAIMER = (
    "Empirical 90% prediction interval calibrated from historical out-of-sample "
    "chronological residuals; not a guarantee of 90% coverage under changing "
    "groundwater conditions."
)


def _is_valid_finite_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(float(value))


def _prepare_feature_frame(records: pd.DataFrame | list[dict[str, Any]]) -> pd.DataFrame:
    df = pd.DataFrame(records) if not isinstance(records, pd.DataFrame) else records.copy()
    missing = [col for col in SELECTED_FEATURES if col not in df.columns]
    if missing:
        raise ValueError(f"Missing required input features: {missing}")
    return df[SELECTED_FEATURES]


def load_v1_artifacts() -> tuple[Any, Any]:
    """Load the saved V1 preprocessing pipeline and trained model."""
    preprocessor = joblib.load(PREPROCESSOR_ARTIFACT_PATH)
    model = joblib.load(MODEL_ARTIFACT_PATH)
    return preprocessor, model


def load_v1_calibration(
    calibration_path: Path = CALIBRATION_ARTIFACT_PATH,
) -> dict[str, Any]:
    """Load and validate the V1 conformal calibration artifact."""
    path = Path(calibration_path)
    if not path.is_file():
        raise FileNotFoundError(f"V1 calibration artifact not found: {path}")

    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise ValueError(f"Invalid V1 calibration JSON in {path}: {error}") from error

    if not isinstance(payload, dict):
        raise ValueError(f"V1 calibration artifact must be a JSON object: {path}")

    raw_half_width = payload.get("half_width_m_exact", payload.get("half_width_m"))
    if not _is_valid_finite_number(raw_half_width) or float(raw_half_width) < 0.0:
        raise ValueError("Calibration artifact must define a non-negative finite half_width_m.")

    nominal_coverage = payload.get("nominal_coverage")
    if not _is_valid_finite_number(nominal_coverage) or not (0.0 < float(nominal_coverage) < 1.0):
        raise ValueError("Calibration artifact must define nominal_coverage strictly between 0 and 1.")

    clamp_m = payload.get("lower_bound_clamp_m", 0.0)
    if not _is_valid_finite_number(clamp_m):
        raise ValueError("Calibration artifact lower_bound_clamp_m must be finite when provided.")

    return payload


def compute_prediction_interval(
    prediction: float,
    calibration: dict[str, Any],
) -> tuple[float, float]:
    """Compute (lower_m_bgl, upper_m_bgl) around a point prediction."""
    if not _is_valid_finite_number(prediction):
        raise ValueError("Point prediction must be a finite number.")

    raw_half_width = calibration.get("half_width_m_exact", calibration.get("half_width_m"))
    if not _is_valid_finite_number(raw_half_width) or float(raw_half_width) < 0.0:
        raise ValueError("Calibration half_width_m must be a non-negative finite number.")

    clamp_m = float(calibration.get("lower_bound_clamp_m", 0.0))
    pred = float(prediction)
    half_width = float(raw_half_width)

    raw_lower = pred - half_width
    # Groundwater depth in m bgl cannot be negative; preserve lower <= pred if pred < clamp.
    bounded_lower = max(clamp_m, raw_lower) if pred >= clamp_m else raw_lower
    raw_upper = pred + half_width

    return round(bounded_lower, 4), round(raw_upper, 4)


def predict_groundwater_level(records: pd.DataFrame | list[dict[str, Any]]) -> list[float]:
    """Predict groundwater_level_mean_m (m bgl) from V1 input features."""
    features = _prepare_feature_frame(records)
    preprocessor, model = load_v1_artifacts()
    transformed = preprocessor.transform(features)
    preds = model.predict(transformed)
    return [round(float(val), 4) for val in preds]


def predict_groundwater_level_with_interval(
    records: pd.DataFrame | list[dict[str, Any]],
    *,
    preprocessor: Any = None,
    model: Any = None,
    calibration: Any = _UNSET,
    calibration_path: Path = CALIBRATION_ARTIFACT_PATH,
    require_calibration: bool = True,
) -> list[dict[str, Any]]:
    """Predict V1 groundwater depth (m bgl) with calibrated 90% prediction bounds."""
    features = _prepare_feature_frame(records)

    if preprocessor is None or model is None:
        loaded_preprocessor, loaded_model = load_v1_artifacts()
        preprocessor = preprocessor or loaded_preprocessor
        model = model or loaded_model

    resolved_calibration: dict[str, Any] | None
    if calibration is _UNSET:
        try:
            resolved_calibration = load_v1_calibration(calibration_path)
        except FileNotFoundError:
            if require_calibration:
                raise
            resolved_calibration = None
    elif calibration is None:
        if require_calibration:
            raise FileNotFoundError(f"V1 calibration artifact not loaded: {calibration_path}")
        resolved_calibration = None
    else:
        resolved_calibration = calibration

    transformed = preprocessor.transform(features)
    preds = model.predict(transformed)

    results: list[dict[str, Any]] = []
    for val in preds:
        pred_float = float(val)
        point = round(pred_float, 4)
        if resolved_calibration is not None:
            lower, upper = compute_prediction_interval(pred_float, resolved_calibration)
            results.append(
                {
                    "predicted_groundwater_level_m_bgl": point,
                    "predicted_groundwater_level_lower_m_bgl": lower,
                    "predicted_groundwater_level_upper_m_bgl": upper,
                    "prediction_interval_level": float(resolved_calibration["nominal_coverage"]),
                    "prediction_interval_method": resolved_calibration.get(
                        "method",
                        "chronological_expanding_window_oos_conformal",
                    ),
                    "prediction_interval_disclaimer": resolved_calibration.get(
                        "limitations",
                        DEFAULT_INTERVAL_DISCLAIMER,
                    ),
                }
            )
        else:
            results.append(
                {
                    "predicted_groundwater_level_m_bgl": point,
                    "predicted_groundwater_level_lower_m_bgl": None,
                    "predicted_groundwater_level_upper_m_bgl": None,
                    "prediction_interval_level": None,
                    "prediction_interval_method": None,
                    "prediction_interval_disclaimer": None,
                }
            )

    return results
