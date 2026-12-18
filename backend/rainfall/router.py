"""FastAPI router for on-demand Ridge Regression rainfall prediction."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Literal

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

from backend.rainfall.predict import (
    ModelArtifactError,
    UnknownDistrictError,
    UnsupportedYearError,
    get_districts_list,
    get_health_info,
    get_model_info,
    load_assets,
    predict_district_rainfall,
)

router = APIRouter(tags=["rainfall"])

_ESTIMATES_PATH = Path(__file__).with_name("estimates.json")


class RainfallPredictRequest(BaseModel):
    district_id: str = Field(min_length=1, max_length=64)
    year: int = Field(default=2027, ge=1990, le=2100)


class QuarterPredictionResponse(BaseModel):
    quarter: Literal["Q1", "Q2", "Q3", "Q4"]
    period: str
    predicted_rainfall_mm: float
    historical_median_mm: float
    historical_mae_mm: float


class RainfallPredictResponse(BaseModel):
    district_id: str
    district: str
    year: int
    model: str
    model_version: str
    unit: str
    prediction_type: str
    inference_mode: str
    data_through: str
    quarters: list[QuarterPredictionResponse]
    annual_predicted_rainfall_mm: float
    annual_historical_median_sum_mm: float
    deviation_percentage: float | None
    rainfall_status: str


@router.get("/rainfall/health")
def rainfall_health():
    """Health check for the rainfall ML model and historical dataset."""
    try:
        return get_health_info()
    except ModelArtifactError:
        raise HTTPException(status_code=503, detail="Rainfall model is unavailable.")
    except Exception:
        raise HTTPException(status_code=500, detail="Unexpected internal server error.")


@router.get("/rainfall/districts")
def rainfall_districts():
    """Return all 36 supported Maharashtra districts with coordinates."""
    try:
        districts = get_districts_list()
        return {"count": len(districts), "districts": districts}
    except ModelArtifactError:
        raise HTTPException(status_code=503, detail="Rainfall model is unavailable.")
    except Exception:
        raise HTTPException(status_code=500, detail="Unexpected internal server error.")


@router.get("/rainfall/model-info")
def rainfall_model_info():
    """Return rainfall model metadata, coverage, and validation metrics."""
    try:
        return get_model_info()
    except ModelArtifactError:
        raise HTTPException(status_code=503, detail="Rainfall model is unavailable.")
    except Exception:
        raise HTTPException(status_code=500, detail="Unexpected internal server error.")


@router.post("/rainfall/predict", response_model=RainfallPredictResponse)
def rainfall_predict(request: RainfallPredictRequest):
    """Execute on-demand Ridge Regression inference for a district and year."""
    try:
        return predict_district_rainfall(
            district_id=request.district_id,
            year=request.year,
        )
    except UnknownDistrictError as exc:
        raise HTTPException(status_code=404, detail=str(exc))
    except UnsupportedYearError as exc:
        raise HTTPException(status_code=422, detail=str(exc))
    except ModelArtifactError:
        raise HTTPException(status_code=503, detail="Rainfall model is unavailable.")
    except Exception:
        raise HTTPException(status_code=500, detail="Unexpected internal server error.")


@router.get("/rainfall/{district_id}")
def rainfall_legacy_estimates(district_id: str):
    """Preserved legacy GET route returning bundled precomputed 2027 estimates."""
    try:
        load_assets()
        if not _ESTIMATES_PATH.exists():
            raise HTTPException(status_code=503, detail="Precomputed estimates unavailable.")
        rows = json.loads(_ESTIMATES_PATH.read_text(encoding="utf-8"))
        result = [r for r in rows if r.get("district_id") == district_id]
        if not result:
            raise HTTPException(status_code=404, detail="Unknown district ID")
        return {"district_id": district_id, "estimates": result}
    except HTTPException:
        raise
    except ModelArtifactError:
        raise HTTPException(status_code=503, detail="Rainfall model is unavailable.")
    except Exception:
        raise HTTPException(status_code=500, detail="Unexpected internal server error.")
