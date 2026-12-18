# AquaSense Groundwater Level Forecasting — Version 1 Report

## Dataset & Split Policy
- **Target:** `groundwater_level_mean_m` (metres below ground level)
- **Genuine observations used:** `360` rows (`groundwater_imputed == False`, 2021-01 to 2023-08)
- **Imputed rows excluded:** All `1,620` rows with `groundwater_imputed == True`
- **Validation:** Expanding-window chronological CV (3 folds) + `2023` chronological holdout (`271` train / `89` test)

## Selected Features (V1)
- **Categorical:** `district`, `season`
- **Numeric:** `month`, `prev_reading_level_m`, `months_since_prev_reading`

## Excluded Features (Leakage Prevention)
- `level_change_from_prev_m`, `district_mean_gw_level_m`, `district_mean_rainfall_mm`, `rainfall_anomaly_mm`, `rain_since_prev_reading_mm`, `rain_last3m_mm`, `rain_last12m_mm`, `groundwater_observations`, `groundwater_stations`

## Chronological Validation Metrics

| Model | CV Mean MAE (m) | CV Mean RMSE (m) | CV Mean R² | 2023 Holdout MAE (m) | 2023 Holdout RMSE (m) | 2023 Holdout R² |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| DummyRegressor | 2.0759 | 2.7901 | -0.7580 | 2.2159 | 3.2900 | -0.3917 |
| RandomForestRegressor | 1.6328 | 2.2780 | -0.2485 | 1.5306 | 2.4552 | 0.2250 |
| HistGradientBoostingRegressor | 1.7108 | 2.3866 | -0.3827 | 1.4857 | 2.4036 | 0.2572 |

## Best Validated Model: `RandomForestRegressor`
- Selected by lowest expanding-window CV Mean RMSE.
- Final deployable artifacts were fit on all `360` genuine chronological observations after validation:
  - `groundwater_level_v1_model.joblib`
  - `groundwater_level_v1_preprocessor.joblib`
  - `groundwater_level_v1_pipeline.joblib`
