"""Version 1 training and chronological validation for Groundwater Level Forecasting."""

from __future__ import annotations

import json
from typing import Any

import joblib
import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.dummy import DummyRegressor
from sklearn.ensemble import HistGradientBoostingRegressor, RandomForestRegressor
from sklearn.impute import SimpleImputer
from sklearn.metrics import mean_absolute_error, r2_score, root_mean_squared_error
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, OrdinalEncoder

try:
    from .config import (
        ARTIFACTS_DIR,
        CATEGORICAL_FEATURES,
        DATASET_PATH,
        EXCLUDED_FEATURES,
        IMPUTED_FLAG_COLUMN,
        METRICS_JSON_PATH,
        MODEL_ARTIFACT_PATH,
        NUMERIC_FEATURES,
        PIPELINE_ARTIFACT_PATH,
        PREPROCESSOR_ARTIFACT_PATH,
        RANDOM_STATE,
        REPORT_MD_PATH,
        SELECTED_FEATURES,
        TARGET_COLUMN,
    )
except ImportError:
    from config import (
        ARTIFACTS_DIR,
        CATEGORICAL_FEATURES,
        DATASET_PATH,
        EXCLUDED_FEATURES,
        IMPUTED_FLAG_COLUMN,
        METRICS_JSON_PATH,
        MODEL_ARTIFACT_PATH,
        NUMERIC_FEATURES,
        PIPELINE_ARTIFACT_PATH,
        PREPROCESSOR_ARTIFACT_PATH,
        RANDOM_STATE,
        REPORT_MD_PATH,
        SELECTED_FEATURES,
        TARGET_COLUMN,
    )

# Expanding-window chronological CV cutoffs (year_month boundaries).
EXPANDING_FOLDS = [
    ("fold_1_2022_h1", "2021-11", "2022-01", "2022-05"),
    ("fold_2_2022_h2", "2022-05", "2022-08", "2022-11"),
    ("fold_3_2023", "2022-11", "2023-01", "2023-08"),
]


def load_genuine_observations() -> pd.DataFrame:
    """Load dataset, retain only actual groundwater observations, and sort chronologically."""
    df = pd.read_csv(DATASET_PATH)

    # Guard against using imputed groundwater values as ground truth.
    genuine = df[df[IMPUTED_FLAG_COLUMN] == False].copy()  # noqa: E712
    if genuine.empty:
        raise ValueError("No genuine groundwater observations found.")
    if genuine[IMPUTED_FLAG_COLUMN].any():
        raise ValueError("Imputed groundwater rows detected in genuine subset.")

    # Verify no leaky feature slipped into SELECTED_FEATURES.
    overlap = set(SELECTED_FEATURES) & set(EXCLUDED_FEATURES)
    if overlap:
        raise ValueError(f"Excluded leaky features present in selection: {sorted(overlap)}")

    genuine = genuine.sort_values(["year", "month", "district"]).reset_index(drop=True)
    return genuine


def build_ohe_preprocessor() -> ColumnTransformer:
    """Preprocessing pipeline for DummyRegressor and RandomForestRegressor."""
    return ColumnTransformer(
        transformers=[
            (
                "cat",
                OneHotEncoder(handle_unknown="ignore", sparse_output=False),
                CATEGORICAL_FEATURES,
            ),
            (
                "num",
                SimpleImputer(strategy="median", add_indicator=True),
                NUMERIC_FEATURES,
            ),
        ]
    )


def build_hgb_preprocessor() -> ColumnTransformer:
    """Preprocessing pipeline with native categorical and missing-value support for HGBR."""
    return ColumnTransformer(
        transformers=[
            (
                "cat",
                OrdinalEncoder(
                    handle_unknown="use_encoded_value",
                    unknown_value=np.nan,
                ),
                CATEGORICAL_FEATURES,
            ),
            ("num", "passthrough", NUMERIC_FEATURES),
        ]
    )


def build_candidate_pipelines() -> dict[str, Pipeline]:
    """Return un-fitted candidate model pipelines."""
    cat_indices = list(range(len(CATEGORICAL_FEATURES)))
    return {
        "DummyRegressor": Pipeline(
            [
                ("preprocessor", build_ohe_preprocessor()),
                ("regressor", DummyRegressor(strategy="mean")),
            ]
        ),
        "RandomForestRegressor": Pipeline(
            [
                ("preprocessor", build_ohe_preprocessor()),
                (
                    "regressor",
                    RandomForestRegressor(
                        n_estimators=300,
                        max_depth=8,
                        min_samples_leaf=3,
                        random_state=RANDOM_STATE,
                        n_jobs=-1,
                    ),
                ),
            ]
        ),
        "HistGradientBoostingRegressor": Pipeline(
            [
                ("preprocessor", build_hgb_preprocessor()),
                (
                    "regressor",
                    HistGradientBoostingRegressor(
                        categorical_features=cat_indices,
                        max_iter=200,
                        max_depth=5,
                        learning_rate=0.05,
                        min_samples_leaf=10,
                        l2_regularization=1.0,
                        random_state=RANDOM_STATE,
                    ),
                ),
            ]
        ),
    }


def compute_metrics(y_true: pd.Series, y_pred: np.ndarray) -> dict[str, float]:
    """Compute MAE, RMSE, and R^2 on genuine groundwater targets."""
    return {
        "mae": round(float(mean_absolute_error(y_true, y_pred)), 4),
        "rmse": round(float(root_mean_squared_error(y_true, y_pred)), 4),
        "r2": round(float(r2_score(y_true, y_pred)), 4),
    }


def evaluate_models(df: pd.DataFrame) -> dict[str, Any]:
    """Run expanding-window chronological CV and 2023 chronological holdout evaluation."""
    pipelines = build_candidate_pipelines()
    results: dict[str, Any] = {}

    for model_name in pipelines:
        fold_metrics = []
        for fold_name, train_end, val_start, val_end in EXPANDING_FOLDS:
            train_df = df[df["year_month"] <= train_end]
            val_df = df[(df["year_month"] >= val_start) & (df["year_month"] <= val_end)]

            # Recreate fresh un-fitted pipeline per fold to guarantee zero state leakage.
            pipe = build_candidate_pipelines()[model_name]
            pipe.fit(train_df[SELECTED_FEATURES], train_df[TARGET_COLUMN])
            preds = pipe.predict(val_df[SELECTED_FEATURES])

            metrics = compute_metrics(val_df[TARGET_COLUMN], preds)
            fold_metrics.append(
                {
                    "fold": fold_name,
                    "train_rows": int(len(train_df)),
                    "val_rows": int(len(val_df)),
                    "train_range": f"{train_df['year_month'].min()}..{train_df['year_month'].max()}",
                    "val_range": f"{val_df['year_month'].min()}..{val_df['year_month'].max()}",
                    **metrics,
                }
            )

        # Final chronological holdout: train <= 2022 (271 rows), test == 2023 (89 rows).
        train_holdout = df[df["year"] <= 2022]
        test_holdout = df[df["year"] == 2023]
        holdout_pipe = build_candidate_pipelines()[model_name]
        holdout_pipe.fit(train_holdout[SELECTED_FEATURES], train_holdout[TARGET_COLUMN])
        holdout_preds = holdout_pipe.predict(test_holdout[SELECTED_FEATURES])
        holdout_metrics = compute_metrics(test_holdout[TARGET_COLUMN], holdout_preds)

        results[model_name] = {
            "cv_mean_mae": round(float(np.mean([m["mae"] for m in fold_metrics])), 4),
            "cv_mean_rmse": round(float(np.mean([m["rmse"] for m in fold_metrics])), 4),
            "cv_mean_r2": round(float(np.mean([m["r2"] for m in fold_metrics])), 4),
            "holdout_2023": {
                "train_rows": int(len(train_holdout)),
                "test_rows": int(len(test_holdout)),
                **holdout_metrics,
            },
            "folds": fold_metrics,
        }

    return results


def write_markdown_report(
    best_model_name: str,
    eval_results: dict[str, Any],
    total_genuine_rows: int,
) -> None:
    """Save a concise Markdown summary of V1 validation metrics and selected features."""
    lines = [
        "# AquaSense Groundwater Level Forecasting — Version 1 Report",
        "",
        "## Dataset & Split Policy",
        f"- **Target:** `{TARGET_COLUMN}` (metres below ground level)",
        f"- **Genuine observations used:** `{total_genuine_rows}` rows (`{IMPUTED_FLAG_COLUMN} == False`, 2021-01 to 2023-08)",
        "- **Imputed rows excluded:** All `1,620` rows with `groundwater_imputed == True`",
        "- **Validation:** Expanding-window chronological CV (3 folds) + `2023` chronological holdout (`271` train / `89` test)",
        "",
        "## Selected Features (V1)",
        "- **Categorical:** `district`, `season`",
        "- **Numeric:** `month`, `prev_reading_level_m`, `months_since_prev_reading`",
        "",
        "## Excluded Features (Leakage Prevention)",
        "- " + ", ".join(f"`{col}`" for col in EXCLUDED_FEATURES),
        "",
        "## Chronological Validation Metrics",
        "",
        "| Model | CV Mean MAE (m) | CV Mean RMSE (m) | CV Mean R² | 2023 Holdout MAE (m) | 2023 Holdout RMSE (m) | 2023 Holdout R² |",
        "| :--- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]

    for name, res in eval_results.items():
        h = res["holdout_2023"]
        lines.append(
            f"| {name} | {res['cv_mean_mae']:.4f} | {res['cv_mean_rmse']:.4f} | {res['cv_mean_r2']:.4f} "
            f"| {h['mae']:.4f} | {h['rmse']:.4f} | {h['r2']:.4f} |"
        )

    lines.extend(
        [
            "",
            f"## Best Validated Model: `{best_model_name}`",
            "- Selected by lowest expanding-window CV Mean RMSE.",
            f"- Final deployable artifacts were fit on all `{total_genuine_rows}` genuine chronological observations after validation:",
            f"  - `{MODEL_ARTIFACT_PATH.name}`",
            f"  - `{PREPROCESSOR_ARTIFACT_PATH.name}`",
            f"  - `{PIPELINE_ARTIFACT_PATH.name}`",
        ]
    )

    REPORT_MD_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)

    df = load_genuine_observations()
    eval_results = evaluate_models(df)

    # Select best validated model (lowest CV Mean RMSE, tie-break on 2023 Holdout RMSE).
    best_model_name = min(
        eval_results,
        key=lambda name: (
            eval_results[name]["cv_mean_rmse"],
            eval_results[name]["holdout_2023"]["rmse"],
        ),
    )

    # Refit winning pipeline on all genuine chronological observations for deployment.
    best_pipeline = build_candidate_pipelines()[best_model_name]
    best_pipeline.fit(df[SELECTED_FEATURES], df[TARGET_COLUMN])

    fitted_preprocessor = best_pipeline.named_steps["preprocessor"]
    fitted_regressor = best_pipeline.named_steps["regressor"]

    joblib.dump(fitted_regressor, MODEL_ARTIFACT_PATH)
    joblib.dump(fitted_preprocessor, PREPROCESSOR_ARTIFACT_PATH)
    joblib.dump(best_pipeline, PIPELINE_ARTIFACT_PATH)

    summary_payload = {
        "version": "v1",
        "target": TARGET_COLUMN,
        "total_genuine_rows": int(len(df)),
        "date_range": f"{df['year_month'].min()}..{df['year_month'].max()}",
        "selected_features": SELECTED_FEATURES,
        "excluded_features": EXCLUDED_FEATURES,
        "best_model": best_model_name,
        "evaluation": eval_results,
    }
    METRICS_JSON_PATH.write_text(json.dumps(summary_payload, indent=2) + "\n", encoding="utf-8")
    write_markdown_report(best_model_name, eval_results, len(df))

    print(f"Genuine rows loaded: {len(df)} ({df['year_month'].min()} to {df['year_month'].max()})")
    print(f"Best validated model: {best_model_name}")
    for name, res in eval_results.items():
        h = res["holdout_2023"]
        print(
            f"  {name:30s} | CV RMSE={res['cv_mean_rmse']:.4f}, MAE={res['cv_mean_mae']:.4f}, R2={res['cv_mean_r2']:.4f} "
            f"| 2023 Holdout RMSE={h['rmse']:.4f}, MAE={h['mae']:.4f}, R2={h['r2']:.4f}"
        )


if __name__ == "__main__":
    main()
