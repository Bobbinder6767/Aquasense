# AquaSense Groundwater Model V1 — 90% Prediction Interval Calibration

## Calibration Method
- **Method:** Split / Out-of-Sample Chronological Conformal Calibration (symmetric absolute residuals `|y_true - y_pred|`).
- **Nominal coverage:** `90%` (`alpha = 0.1`)
- **Calibration sample count:** `241` strictly out-of-sample predictions across the 3 expanding-window chronological folds.
- **Finite-sample conformal rank:** `218` of `241` (`ceil((n + 1) * 0.90)`).
- **Calibrated half-width:** `±3.5326 m bgl` (lower bound clamped at `0.0 m bgl`).
- **Overall OOS empirical coverage:** `90.46%`.
- **Existing deployed V1 model artifacts:** Unchanged and not retrained.

## Fold-Level Out-of-Sample Residual Summary

| Fold | Train Range | Cal. Range | Cal. Rows | Fold q90 (m) | Mean Residual (m) | Global q90 Coverage |
| :--- | :--- | :--- | ---: | ---: | ---: | ---: |
| fold_1_2022_h1 | 2021-01..2021-11 | 2022-01..2022-05 | 84 | 4.3287 | +1.0988 | 83.33% |
| fold_2_2022_h2 | 2021-01..2022-05 | 2022-08..2022-11 | 68 | 3.0761 | -0.6563 | 95.59% |
| fold_3_2023 | 2021-01..2022-11 | 2023-01..2023-08 | 89 | 2.9113 | +0.0439 | 93.26% |

## Temporal Transfer Check (2022 OOS -> 2023 Holdout)
- Calibrating solely on `2022` OOS residuals (`152` rows, half-width `±3.7907 m`) achieved `93.26%` empirical coverage on the held-out `2023` observations (`89` rows).

## Limitations
- Empirical 90% prediction interval calibrated from historical out-of-sample chronological residuals (2021-01 to 2023-08). It assumes future forecast errors remain comparable to past residuals and is not a guarantee of 90% coverage under changing groundwater, extraction, or climate conditions.
- Because residuals vary across seasons and years (e.g., `fold_1_2022_h1` mean residual `+1.0988 m` vs `fold_2_2022_h2` `-0.6563 m`), coverage can fluctuate under regime shifts, extreme monsoons, or altered pumping patterns.
