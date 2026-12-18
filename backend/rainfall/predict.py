"""Dynamic on-demand Ridge Regression rainfall inference engine.

Uses Python's standard library only so it never conflicts with the groundwater
server's scikit-learn version. Reproduces the exact feature engineering from
`backend/rainfall/train.py` and evaluates the exported coefficients in
`ridge_v1.json` at request time.
"""

from __future__ import annotations

import calendar
import collections
import csv
from dataclasses import dataclass
from functools import lru_cache
import json
import math
from pathlib import Path
import statistics
from typing import Any

RAINFALL_DIR = Path(__file__).resolve().parent

QUARTER_PERIODS: dict[int, str] = {
    1: "Jan-Mar",
    2: "Apr-Jun",
    3: "Jul-Sep",
    4: "Oct-Dec",
}

EXPECTED_FEATURES: tuple[str, ...] = (
    "mean10",
    "median10",
    "mean5",
    "sample_sd10",
    "lag2",
    "lag3",
    "Q1",
    "Q2",
    "Q3",
    "Q4",
)


class RainfallInferenceError(Exception):
    """Base error for rainfall inference."""


class UnknownDistrictError(RainfallInferenceError):
    """Raised when a district_id is not present in the dataset."""


class UnsupportedYearError(RainfallInferenceError):
    """Raised when a forecast year lacks a complete Y-11..Y-2 historical window."""


class ModelArtifactError(RainfallInferenceError):
    """Raised when required model artifacts or historical data are invalid/missing."""


@dataclass(frozen=True)
class DistrictInfo:
    district_id: str
    name: str
    state: str
    latitude: float
    longitude: float


@dataclass(frozen=True)
class RainfallAssets:
    districts: dict[str, DistrictInfo]
    quarterly_totals: dict[str, dict[tuple[int, int], float]]
    available_years: tuple[int, ...]
    data_min_year: int
    data_max_year: int
    data_through: str
    features: tuple[str, ...]
    coefficients: tuple[float, ...]
    intercept: float
    metrics: dict[str, Any]
    supported_forecast_years: tuple[int, ...]


def _classify_status(deviation_pct: float | None) -> str:
    if deviation_pct is None:
        return "baseline_unavailable"
    if deviation_pct < -10.0:
        return "below_baseline"
    if deviation_pct > 10.0:
        return "above_baseline"
    return "near_baseline"


@lru_cache(maxsize=1)
def load_assets() -> RainfallAssets:
    """Load and validate immutable rainfall datasets, metrics, and Ridge coefficients."""
    districts_path = RAINFALL_DIR / "districts.csv"
    monthly_path = RAINFALL_DIR / "monthly.csv"
    ridge_path = RAINFALL_DIR / "ridge_v1.json"
    metrics_path = RAINFALL_DIR / "metrics.json"

    for required in (districts_path, monthly_path, ridge_path, metrics_path):
        if not required.exists():
            raise ModelArtifactError(f"Missing required rainfall artifact: {required.name}")

    try:
        districts: dict[str, DistrictInfo] = {}
        with districts_path.open("r", encoding="utf-8", newline="") as handle:
            for row in csv.DictReader(handle):
                d_id = (row.get("district_id") or "").strip()
                if not d_id:
                    raise ModelArtifactError("Empty district_id in districts.csv")
                districts[d_id] = DistrictInfo(
                    district_id=d_id,
                    name=(row.get("name") or "").strip(),
                    state=(row.get("state") or "").strip(),
                    latitude=float(row["latitude"]),
                    longitude=float(row["longitude"]),
                )

        monthly: dict[str, dict[tuple[int, int], float]] = collections.defaultdict(dict)
        max_ym = (0, 0)
        min_year = 9999
        max_year = 0

        with monthly_path.open("r", encoding="utf-8", newline="") as handle:
            for row in csv.DictReader(handle):
                d_id = (row.get("district_id") or "").strip()
                year = int(row["year"])
                month = int(row["month"])
                mm_day = float(row["mm_day"])
                if not math.isfinite(mm_day) or mm_day < 0:
                    raise ModelArtifactError(
                        f"Invalid mm_day value for {d_id} {year}-{month:02d}"
                    )
                if (year, month) in monthly[d_id]:
                    raise ModelArtifactError(
                        f"Duplicate monthly record for {d_id} {year}-{month:02d}"
                    )
                days_in_month = calendar.monthrange(year, month)[1]
                monthly[d_id][(year, month)] = mm_day * days_in_month
                if (year, month) > max_ym:
                    max_ym = (year, month)
                if year < min_year:
                    min_year = year
                if year > max_year:
                    max_year = year

        if set(monthly.keys()) != set(districts.keys()):
            raise ModelArtifactError("Mismatch between districts.csv and monthly.csv district IDs")

        quarterly_totals: dict[str, dict[tuple[int, int], float]] = {}
        all_years = sorted({y for ym in next(iter(monthly.values())).keys() for y in (ym[0],)})
        for d_id, ym_map in monthly.items():
            q_map: dict[tuple[int, int], float] = {}
            for y in all_years:
                for q in range(1, 5):
                    months = range(3 * q - 2, 3 * q + 1)
                    if not all((y, m) in ym_map for m in months):
                        raise ModelArtifactError(f"Missing monthly data for {d_id} {y} Q{q}")
                    q_map[(y, q)] = sum(ym_map[(y, m)] for m in months)
            quarterly_totals[d_id] = q_map

        ridge_raw = json.loads(ridge_path.read_text(encoding="utf-8"))
        features = tuple(ridge_raw["features"])
        coefficients = tuple(float(c) for c in ridge_raw["coefficients"])
        intercept = float(ridge_raw["intercept"])

        if features != EXPECTED_FEATURES:
            raise ModelArtifactError(
                f"Unexpected feature ordering in ridge_v1.json: {features}"
            )
        if len(coefficients) != len(features):
            raise ModelArtifactError("Coefficient count mismatch in ridge_v1.json")
        if not math.isfinite(intercept) or any(not math.isfinite(c) for c in coefficients):
            raise ModelArtifactError("Non-finite model parameters in ridge_v1.json")

        metrics = json.loads(metrics_path.read_text(encoding="utf-8"))

        # Supported years Y are those where Y-11..Y-2 all exist in historical data.
        # E.g. data 1991..2025 -> Y-11 >= 1991 => Y >= 2002; Y-2 <= 2025 => Y <= 2027.
        supported_years = tuple(
            y for y in range(min_year + 11, max_year + 3)
            if all((hist_y, q) in next(iter(quarterly_totals.values()))
                   for hist_y in range(y - 11, y - 1)
                   for q in range(1, 5))
        )

        return RainfallAssets(
            districts=districts,
            quarterly_totals=quarterly_totals,
            available_years=tuple(all_years),
            data_min_year=min_year,
            data_max_year=max_year,
            data_through=f"{max_ym[0]}-{max_ym[1]:02d}",
            features=features,
            coefficients=coefficients,
            intercept=intercept,
            metrics=metrics,
            supported_forecast_years=supported_years,
        )
    except ModelArtifactError:
        raise
    except Exception as exc:
        raise ModelArtifactError(f"Failed to load rainfall artifacts: {exc}") from exc


def build_feature_vector(
    assets: RainfallAssets,
    district_id: str,
    year: int,
    quarter: int,
) -> tuple[list[float], float]:
    """Reproduce `train.py` `sample(d, y, q)` and return (features, median10)."""
    q_totals = assets.quarterly_totals[district_id]
    past = [q_totals[(hist_y, quarter)] for hist_y in range(year - 11, year - 1)]

    mean10 = statistics.mean(past)
    median10 = statistics.median(past)
    mean5 = statistics.mean(past[-5:])
    sample_sd10 = statistics.stdev(past)
    lag2 = past[-1]
    lag3 = past[-2]
    q_one_hot = [1.0 if quarter == idx else 0.0 for idx in range(1, 5)]

    features = [
        float(mean10),
        float(median10),
        float(mean5),
        float(sample_sd10),
        float(lag2),
        float(lag3),
        *q_one_hot,
    ]
    return features, float(median10)


def predict_district_rainfall(district_id: str, year: int = 2027) -> dict[str, Any]:
    """Run on-demand Ridge Regression inference for all 4 quarters of `year`."""
    assets = load_assets()

    normalized_id = district_id.strip()
    if normalized_id not in assets.districts:
        raise UnknownDistrictError(f"Unsupported district_id: {district_id}")

    if year not in assets.supported_forecast_years:
        min_y = assets.supported_forecast_years[0]
        max_y = assets.supported_forecast_years[-1]
        raise UnsupportedYearError(
            f"Unsupported forecast year {year}. Supported years: {min_y} to {max_y}."
        )

    district = assets.districts[normalized_id]
    ridge_mae_by_q = assets.metrics["test_2021_25"]["ridge"]["mae_by_quarter_mm"]

    quarters_out: list[dict[str, Any]] = []
    annual_pred = 0.0
    annual_median_sum = 0.0

    for quarter in range(1, 5):
        feature_vec, median10 = build_feature_vector(assets, normalized_id, year, quarter)
        raw_pred = assets.intercept + sum(
            x * b for x, b in zip(feature_vec, assets.coefficients)
        )
        clamped_pred = max(0.0, raw_pred)
        rounded_pred = round(clamped_pred, 1)
        rounded_median = round(median10, 1)

        annual_pred += rounded_pred
        annual_median_sum += rounded_median

        quarters_out.append(
            {
                "quarter": f"Q{quarter}",
                "period": QUARTER_PERIODS[quarter],
                "predicted_rainfall_mm": rounded_pred,
                "historical_median_mm": rounded_median,
                "historical_mae_mm": round(float(ridge_mae_by_q[quarter - 1]), 2),
            }
        )

    annual_pred = round(annual_pred, 1)
    annual_median_sum = round(annual_median_sum, 1)

    if annual_median_sum > 0:
        deviation_pct: float | None = round(
            ((annual_pred - annual_median_sum) / annual_median_sum) * 100.0,
            1,
        )
    else:
        deviation_pct = None

    is_historical_replay = year <= assets.data_max_year

    return {
        "district_id": district.district_id,
        "district": district.name,
        "year": year,
        "model": "Ridge Regression",
        "model_version": "rain-v1",
        "unit": "mm",
        "prediction_type": "historical_replay" if is_historical_replay else "seasonal_outlook",
        "inference_mode": "on_demand",
        "data_through": assets.data_through,
        "quarters": quarters_out,
        "annual_predicted_rainfall_mm": annual_pred,
        "annual_historical_median_sum_mm": annual_median_sum,
        "deviation_percentage": deviation_pct,
        "rainfall_status": _classify_status(deviation_pct),
    }


def get_health_info() -> dict[str, Any]:
    """Return health and loaded-asset status for /rainfall/health."""
    assets = load_assets()
    return {
        "status": "healthy",
        "model_loaded": True,
        "historical_dataset_loaded": True,
        "model_version": "rain-v1",
        "supported_district_count": len(assets.districts),
        "available_forecast_years": list(assets.supported_forecast_years),
        "primary_forecast_year": 2027,
        "data_through": assets.data_through,
    }


def get_districts_list() -> list[dict[str, Any]]:
    """Return all 36 supported districts with coordinates."""
    assets = load_assets()
    return [
        {
            "district_id": d.district_id,
            "name": d.name,
            "state": d.state,
            "latitude": d.latitude,
            "longitude": d.longitude,
        }
        for d in sorted(assets.districts.values(), key=lambda item: item.name)
    ]


def get_model_info() -> dict[str, Any]:
    """Return model metadata and validation/test metrics from metrics.json."""
    assets = load_assets()
    ridge_test = assets.metrics["test_2021_25"]["ridge"]
    median_test = assets.metrics["test_2021_25"]["seasonal_median"]
    return {
        "model_name": "Ridge Regression",
        "model_version": "rain-v1",
        "training_data_source": "NASA POWER MERRA-2 (PRECTOTCORR)",
        "historical_data_coverage": f"{assets.data_min_year}-{assets.data_max_year}",
        "data_through": assets.data_through,
        "features": list(assets.features),
        "supported_years": list(assets.supported_forecast_years),
        "primary_forecast_year": 2027,
        "mae_mm": ridge_test["mae_mm"],
        "rmse_mm": ridge_test["rmse_mm"],
        "mae_by_quarter_mm": ridge_test["mae_by_quarter_mm"],
        "baseline_median_mae_mm": median_test["mae_mm"],
        "baseline_median_rmse_mm": median_test["rmse_mm"],
        "historical_validation_methodology": (
            "Rolling 10-year historical window (Y-11 through Y-2) with 2016-2019 "
            "model selection and 2021-2025 out-of-sample backtest across 36 locations."
        ),
        "limitations": [
            "Gridded NASA POWER rainfall near district reference coordinates; not an official district-wide meteorological forecast.",
            "Uses historical rainfall patterns through 2025-12; does not ingest live weather conditions.",
            "MAE and RMSE are historical error magnitudes in mm, not percentage accuracy or confidence intervals.",
        ],
    }
