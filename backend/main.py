from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from backend.ml.model.predict_v1 import (
    load_v1_artifacts,
    load_v1_calibration,
    predict_groundwater_level_with_interval,
)
from backend.rainfall.predict import load_assets as load_rainfall_assets
from backend.rainfall.router import router as rainfall_router



@asynccontextmanager
async def lifespan(app: FastAPI):
    # Load model artifacts once when the API starts; keep point prediction
    # available even if the optional calibration artifact is missing.
    app.state.preprocessor, app.state.model = load_v1_artifacts()
    try:
        app.state.calibration = load_v1_calibration()
    except FileNotFoundError:
        app.state.calibration = None
    load_rainfall_assets()

    yield


app = FastAPI(
    title="AquaSense Groundwater API",
    description="Groundwater level prediction using AquaSense ML Model V1",
    version="1.0.0",
    lifespan=lifespan,
)

# Development CORS configuration.
# Restrict origins before production deployment.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(rainfall_router)
from backend.outlook.router import router as outlook_router
app.include_router(outlook_router)


class PredictionRequest(BaseModel):
    district: str = Field(min_length=1)
    month: int = Field(ge=1, le=12)
    season: str = Field(min_length=1)
    prev_reading_level_m: float = Field(gt=0)
    months_since_prev_reading: float = Field(gt=0)


class PredictionResponse(BaseModel):
    district: str
    predicted_groundwater_level_m_bgl: float
    predicted_groundwater_level_lower_m_bgl: float | None = None
    predicted_groundwater_level_upper_m_bgl: float | None = None
    prediction_interval_level: float | None = None
    prediction_interval_method: str | None = None
    prediction_interval_disclaimer: str | None = None
    unit: str = "metres below ground level"
    model_version: str = "V1"
    prediction_type: str = "model_estimate"


@app.get("/")
def root():
    return {
        "message": "AquaSense Groundwater API is running",
        "version": "1.0.0",
    }


@app.get("/health")
def health():
    return {
        "status": "healthy",
        "model_loaded": hasattr(app.state, "model"),
        "calibration_loaded": getattr(app.state, "calibration", None) is not None,
    }


@app.post("/predict", response_model=PredictionResponse)
def predict(request: PredictionRequest):
    try:
        calibration = getattr(app.state, "calibration", None)
        result = predict_groundwater_level_with_interval(
            [request.model_dump()],
            preprocessor=app.state.preprocessor,
            model=app.state.model,
            calibration=calibration,
            require_calibration=False,
        )[0]

        return PredictionResponse(
            district=request.district,
            predicted_groundwater_level_m_bgl=result["predicted_groundwater_level_m_bgl"],
            predicted_groundwater_level_lower_m_bgl=result["predicted_groundwater_level_lower_m_bgl"],
            predicted_groundwater_level_upper_m_bgl=result["predicted_groundwater_level_upper_m_bgl"],
            prediction_interval_level=result["prediction_interval_level"],
            prediction_interval_method=result["prediction_interval_method"],
            prediction_interval_disclaimer=result["prediction_interval_disclaimer"],
        )

    except Exception as error:
        raise HTTPException(
            status_code=500,
            detail=f"Prediction failed: {str(error)}",
        )
