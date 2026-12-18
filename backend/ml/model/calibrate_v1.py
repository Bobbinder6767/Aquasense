"""Chronological out-of-sample conformal calibration for AquaSense Model V1.

Computes strictly out-of-sample absolute residuals across the V1 expanding-window
chronological cross-validation folds without modifying or retraining the
deployed V1 model artifacts.
"""

from __future__ import annotations

import json
import math
from typing import Any

import numpy as np

try:
    from .config import (
        ARTIFACTS_DIR,
        CALIBRATION_ARTIFACT_PATH,
        CALIBRATION_REPORT_MD_PATH,
        IMPUTED_FLAG_COLUMN,
        SELECTED_FEATURES,
        TARGET_COLUMN,
    )
    from .train_v1 import (
        EXPANDING_FOLDS,
        build_candidate_pipelines,
        load_genuine_observations,
    )
except ImportError:
    from config import (
        ARTIFACTS_DIR,
        CALIBRATION_ARTIFACT_PATH,
        CALIBRATION_REPORT_MD_PATH,
        IMPUTED_FLAG_COLUMN,
        SELECTED_FEATURES,
        TARGET_COLUMN,
    )
    from train_v1 import (
        EXPANDING_FOLDS,
        build_candidate_pipelines,
        load_genuine_observations,
    )

NOMINAL_COVERAGE = 0.90
ALPHA = round(1.0 - NOMINAL_COVERAGE, 4)
LOWER_BOUND_CLAMP_M = 0.0
LIMITATIONS_TEXT = (
    "Empirical 90% prediction interval calibrated from historical out-of-sample "
    "chronological residuals (2021-01 to 2023-08). It assumes future forecast "
    "errors remain comparable to past residuals and is not a guarantee of 90% "
    "coverage under changing groundwater, extraction, or climate conditions."
)


def conformal_quantile(abs_residuals: np.ndarray, alpha: float = ALPHA) -> tuple[float, int]:
    """Return finite-sample conformal quantile and 1-based order rank."""
    n = int(len(abs_residuals))
    if n == 0:
        raise ValueError("Cannot compute conformal quantile from empty residuals.")
    sorted_res = np.sort(abs_residuals.astype(float))
    rank = min(int(math.ceil((n + 1) * (1.0 - alpha))), n)
    return float(sorted_res[rank - 1]), rank


def compute_v1_calibration() -> dict[str, Any]:
    """Run expanding-window chronological OOS calibration for RandomForestRegressor."""
    df = load_genuine_observations()
    fold_records: list[dict[str, Any]] = []
    oos_residuals_by_fold: list[np.ndarray] = []

    for fold_name, train_end, val_start, val_end in EXPANDING_FOLDS:
        train_df = df[df["year_month"] <= train_end]
        val_df = df[(df["year_month"] >= val_start) & (df["year_month"] <= val_end)]
        if train_df.empty or val_df.empty:
            raise ValueError(f"Empty chronological split in fold {fold_name}.")

        # Fresh un-fitted pipeline per fold to guarantee zero leakage.
        pipe = build_candidate_pipelines()["RandomForestRegressor"]
        pipe.fit(train_df[SELECTED_FEATURES], train_df[TARGET_COLUMN])
        preds = pipe.predict(val_df[SELECTED_FEATURES])

        residuals = val_df[TARGET_COLUMN].to_numpy(dtype=float) - preds.astype(float)
        abs_residuals = np.abs(residuals)
        fold_q90, fold_rank = conformal_quantile(abs_residuals, alpha=ALPHA)

        oos_residuals_by_fold.append(residuals)
        fold_records.append(
            {
                "fold": fold_name,
                "train_rows": int(len(train_df)),
                "calibration_rows": int(len(val_df)),
                "train_range": f"{train_df['year_month'].min()}..{train_df['year_month'].max()}",
                "calibration_range": f"{val_df['year_month'].min()}..{val_df['year_month'].max()}",
                "fold_q90_m": round(fold_q90, 4),
                "fold_conformal_rank": fold_rank,
                "mean_signed_residual_m": round(float(np.mean(residuals)), 4),
            }
        )

    all_residuals = np.concatenate(oos_residuals_by_fold)
    all_abs_residuals = np.abs(all_residuals)
    half_width_m, conformal_rank = conformal_quantile(all_abs_residuals, alpha=ALPHA)
    oos_empirical_coverage = float(np.mean(all_abs_residuals <= half_width_m))

    for record, residuals in zip(fold_records, oos_residuals_by_fold):
        record["coverage_with_global_q90"] = round(
            float(np.mean(np.abs(residuals) <= half_width_m)), 4
        )

    # Temporal transfer check: calibrate on 2022 OOS folds only, evaluate on 2023 holdout.
    cal_2022_abs = np.abs(np.concatenate(oos_residuals_by_fold[:2]))
    q90_2022, _ = conformal_quantile(cal_2022_abs, alpha=ALPHA)
    holdout_2023_abs = np.abs(oos_residuals_by_fold[2])
    transfer_2023_coverage = float(np.mean(holdout_2023_abs <= q90_2022))

    return {
        "version": "v1",
        "model": "RandomForestRegressor",
        "target": TARGET_COLUMN,
        "unit": "m_bgl",
        "method": "chronological_expanding_window_oos_conformal",
        "nominal_coverage": NOMINAL_COVERAGE,
        "alpha": ALPHA,
        "residual_definition": "abs(y_true - y_pred)",
        "quantile_formula": "sorted_abs_residuals[ceil((n + 1) * (1 - alpha)) - 1]",
        "calibration_sample_count": int(len(all_abs_residuals)),
        "conformal_rank": conformal_rank,
        "half_width_m": round(half_width_m, 4),
        "half_width_m_exact": half_width_m,
        "lower_bound_clamp_m": LOWER_BOUND_CLAMP_M,
        "oos_empirical_coverage": round(oos_empirical_coverage, 4),
        "temporal_transfer_2022_to_2023": {
            "calibration_folds": [f["fold"] for f in fold_records[:2]],
            "calibration_rows": int(len(cal_2022_abs)),
            "half_width_m": round(q90_2022, 4),
            "evaluation_fold": fold_records[2]["fold"],
            "evaluation_rows": int(len(holdout_2023_abs)),
            "empirical_coverage": round(transfer_2023_coverage, 4),
        },
        "folds": fold_records,
        "limitations": LIMITATIONS_TEXT,
        "source_policy": f"Genuine rows only ({IMPUTED_FLAG_COLUMN} == False); 360 total rows, 241 OOS calibration rows.",
    }


def write_calibration_report(payload: dict[str, Any]) -> None:
    """Save a Markdown summary of the V1 prediction interval calibration."""
    transfer = payload["temporal_transfer_2022_to_2023"]
    lines = [
        "# AquaSense Groundwater Model V1 — 90% Prediction Interval Calibration",
        "",
        "## Calibration Method",
        "- **Method:** Split / Out-of-Sample Chronological Conformal Calibration (symmetric absolute residuals `|y_true - y_pred|`).",
        f"- **Nominal coverage:** `{payload['nominal_coverage']:.0%}` (`alpha = {payload['alpha']}`)",
        f"- **Calibration sample count:** `{payload['calibration_sample_count']}` strictly out-of-sample predictions across the 3 expanding-window chronological folds.",
        f"- **Finite-sample conformal rank:** `{payload['conformal_rank']}` of `{payload['calibration_sample_count']}` (`ceil((n + 1) * 0.90)`).",
        f"- **Calibrated half-width:** `±{payload['half_width_m']:.4f} m bgl` (lower bound clamped at `{payload['lower_bound_clamp_m']:.1f} m bgl`).",
        f"- **Overall OOS empirical coverage:** `{payload['oos_empirical_coverage']:.2%}`.",
        "- **Existing deployed V1 model artifacts:** Unchanged and not retrained.",
        "",
        "## Fold-Level Out-of-Sample Residual Summary",
        "",
        "| Fold | Train Range | Cal. Range | Cal. Rows | Fold q90 (m) | Mean Residual (m) | Global q90 Coverage |",
        "| :--- | :--- | :--- | ---: | ---: | ---: | ---: |",
    ]
    for f in payload["folds"]:
        lines.append(
            f"| {f['fold']} | {f['train_range']} | {f['calibration_range']} | {f['calibration_rows']} "
            f"| {f['fold_q90_m']:.4f} | {f['mean_signed_residual_m']:+.4f} | {f['coverage_with_global_q90']:.2%} |"
        )

    lines.extend(
        [
            "",
            "## Temporal Transfer Check (2022 OOS -> 2023 Holdout)",
            f"- Calibrating solely on `2022` OOS residuals (`{transfer['calibration_rows']}` rows, half-width `±{transfer['half_width_m']:.4f} m`) "
            f"achieved `{transfer['empirical_coverage']:.2%}` empirical coverage on the held-out `2023` observations (`{transfer['evaluation_rows']}` rows).",
            "",
            "## Limitations",
            f"- {payload['limitations']}",
            "- Because residuals vary across seasons and years (e.g., `fold_1_2022_h1` mean residual `+1.0988 m` vs `fold_2_2022_h2` `-0.6563 m`), "
            "coverage can fluctuate under regime shifts, extreme monsoons, or altered pumping patterns.",
        ]
    )

    CALIBRATION_REPORT_MD_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    payload = compute_v1_calibration()
    CALIBRATION_ARTIFACT_PATH.write_text(
        json.dumps(payload, indent=2) + "\n",
        encoding="utf-8",
    )
    write_calibration_report(payload)
    print(f"Saved V1 calibration artifact to: {CALIBRATION_ARTIFACT_PATH}")
    print(
        f"Calibrated 90% half-width: +/-{payload['half_width_m']:.4f} m "
        f"(n={payload['calibration_sample_count']}, OOS coverage={payload['oos_empirical_coverage']:.2%})"
    )


if __name__ == "__main__":
    main()
