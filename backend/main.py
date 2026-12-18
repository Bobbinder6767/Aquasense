
from contextlib import asynccontextmanager

import pandas as pd
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from backend.ml.model.config import SELECTED_FEATURES
from backend.ml.model.predict_v1 import load_v1_artifacts


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Load model artifacts once when the API starts.
    app.state.preprocessor, app.state.model = load_v1_artifacts()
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


class PredictionRequest(BaseModel):
    district: str = Field(min_length=1)
    month: int = Field(ge=1, le=12)
    season: str = Field(min_length=1)
    prev_reading_level_m: float = Field(gt=0)
    months_since_prev_reading: float = Field(gt=0)


class PredictionResponse(BaseModel):
    district: str
    predicted_groundwater_level_m_bgl: float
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
    }


@app.post("/predict", response_model=PredictionResponse)
def predict(request: PredictionRequest):
    try:
        record = pd.DataFrame([request.model_dump()])
        record = record[SELECTED_FEATURES]

        transformed = app.state.preprocessor.transform(record)
        prediction = app.state.model.predict(transformed)[0]

        return PredictionResponse(
            district=request.district,
            predicted_groundwater_level_m_bgl=round(float(prediction), 4),
        )

    except Exception as error:
        raise HTTPException(
            status_code=500,
            detail=f"Prediction failed: {str(error)}",
        )
