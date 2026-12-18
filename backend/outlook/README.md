# AquaSense 2027 experimental telemetry forecast

Separate endpoint: GET /groundwater-v2/forecast?district=Pune and GET /groundwater-v2/districts. The Flutter card appears above V1 automatic inputs. The app uses the bundled predictions immediately and requests cloud inference for supported districts. The selected V1 date is independent. No new production dependencies. This release is fixed to Jan–Dec 2027. It does not ingest new data automatically.

From repo root, with pandas, NumPy, scikit-learn, threadpoolctl, FastAPI and httpx, run:
1. python backend/outlook/prepare.py "path/to/AquaSense_Groundwater.zip"
2. python backend/outlook/train.py
3. python backend/outlook/check.py

Do not commit raw telemetry. The model JSON contains coefficients and anonymous 12-month well histories. Retraining uses the supplied snapshot; future updates require revisiting cutoffs, labels, and quality controls. The source archive's 2026 copies have matching size and CRC. Unique inputs contain 5,091,410 rows from Sep 2022 to 17 Dec 2026. Units say metres. Negative values are provisionally interpreted as depth below ground. Confirm datum, sign, offsets and station quality with the producer before operational use. Nonnegative readings, depths outside 0.01–100 m and duplicate timestamps within each source and site are excluded. Site identity combines district, name and coordinates. Medians by day then month, >=10 reporting days. Latest December is partial.

Require 12 consecutive qualifying months, range >0.05 m, >=3 matching stations per district. Retrospective quality exclusion Sep–Dec 2025 due to suspicious sensor clustering (December statewide station interquartile range 0.42–0.54 m). That window is excluded from both inputs and labels. Errors may be biased by these exclusions and station attrition. District estimates cover participating wells only. No V1 measurements, extraction or rain features mixed in. Twelve direct pooled ridge models use current depth, 12-month mean, same month last year, prior month, trailing three-month mean and target month sine/cosine. Each horizon uses only labels available at its training cutoff. District outputs are medians of nonnegative station estimates.

Backtests use matched reporting stations in each target month and at least three stations. MAE in metres, Ridge / repeat last year's month / persist latest:
- Dec 2024 origin, 272 district-months, leads 1–8: 2.09 / 2.70 / 2.97
- May 2025 origin, 272, leads 1–3 and 8–12: 5.25 / 4.73 / 4.53
- Aug 2025 origin, 209, leads 5–12: 4.38 / 5.49 / 3.79
- Pooled 753: 3.87 / 4.21 / 3.76. At lead 12 alone (47 comparisons): 3.29 / 3.88 / 3.88. No single complete 12-month holdout. Overlapping retrospective checks, no independent 2027 validation. No overall improvement over persistence. Error90 is the per-lead empirical 90th percentile absolute error, not a calibrated prediction interval. Use as a prototype only.
