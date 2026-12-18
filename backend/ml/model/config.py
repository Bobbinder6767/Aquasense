"""Configuration for AquaSense Groundwater Level Forecasting (Version 1)."""

from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[3]
DATASET_PATH = PROJECT_ROOT / "dataset" / "AquaSense_Groundwater_Analysis (1).csv"
MODEL_DIR = Path(__file__).resolve().parent
ARTIFACTS_DIR = MODEL_DIR / "artifacts"

TARGET_COLUMN = "groundwater_level_mean_m"
IMPUTED_FLAG_COLUMN = "groundwater_imputed"

CATEGORICAL_FEATURES = ["district", "season"]
NUMERIC_FEATURES = [
    "month",
    "prev_reading_level_m",
    "months_since_prev_reading",
]
SELECTED_FEATURES = CATEGORICAL_FEATURES + NUMERIC_FEATURES

# Explicitly excluded to prevent target, imputation, or future-data leakage in V1.
EXCLUDED_FEATURES = [
    "level_change_from_prev_m",
    "district_mean_gw_level_m",
    "district_mean_rainfall_mm",
    "rainfall_anomaly_mm",
    "rain_since_prev_reading_mm",
    "rain_last3m_mm",
    "rain_last12m_mm",
    "groundwater_observations",
    "groundwater_stations",
]

RANDOM_STATE = 42

MODEL_ARTIFACT_PATH = ARTIFACTS_DIR / "groundwater_level_v1_model.joblib"
PREPROCESSOR_ARTIFACT_PATH = ARTIFACTS_DIR / "groundwater_level_v1_preprocessor.joblib"
PIPELINE_ARTIFACT_PATH = ARTIFACTS_DIR / "groundwater_level_v1_pipeline.joblib"
REPORT_MD_PATH = ARTIFACTS_DIR / "validation_report_v1.md"
METRICS_JSON_PATH = ARTIFACTS_DIR / "validation_metrics_v1.json"
CALIBRATION_ARTIFACT_PATH = ARTIFACTS_DIR / "groundwater_level_v1_calibration.json"
CALIBRATION_REPORT_MD_PATH = ARTIFACTS_DIR / "calibration_report_v1.md"
