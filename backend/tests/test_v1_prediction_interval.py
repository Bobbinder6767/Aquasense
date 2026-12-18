"""Tests for AquaSense V1 calibrated 90% prediction intervals."""

from __future__ import annotations

import asyncio
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from backend import main as api_main
from backend.ml.model.config import CALIBRATION_ARTIFACT_PATH
from backend.ml.model.predict_v1 import (
    compute_prediction_interval,
    load_v1_artifacts,
    load_v1_calibration,
    predict_groundwater_level,
    predict_groundwater_level_with_interval,
)


class V1PredictionIntervalTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.preprocessor, cls.model = load_v1_artifacts()
        cls.calibration = load_v1_calibration(CALIBRATION_ARTIFACT_PATH)

    def test_calibration_artifact_metadata_and_limitations(self) -> None:
        self.assertEqual(self.calibration["version"], "v1")
        self.assertEqual(self.calibration["nominal_coverage"], 0.9)
        self.assertEqual(self.calibration["calibration_sample_count"], 241)
        self.assertGreater(self.calibration["half_width_m"], 0.0)
        self.assertGreaterEqual(self.calibration["oos_empirical_coverage"], 0.9)
        limitations = self.calibration["limitations"].lower()
        self.assertIn("empirical", limitations)
        self.assertIn("not a guarantee", limitations)

    def test_normal_prediction_behaviour_and_compatibility(self) -> None:
        sample = [
            {
                "district": "Pune",
                "month": 5,
                "season": "pre_monsoon",
                "prev_reading_level_m": 7.65,
                "months_since_prev_reading": 2.0,
            }
        ]
        legacy_preds = predict_groundwater_level(sample)
        interval_preds = predict_groundwater_level_with_interval(
            sample,
            preprocessor=self.preprocessor,
            model=self.model,
            calibration=self.calibration,
        )

        self.assertEqual(len(legacy_preds), 1)
        self.assertEqual(len(interval_preds), 1)
        result = interval_preds[0]
        self.assertEqual(result["predicted_groundwater_level_m_bgl"], legacy_preds[0])
        self.assertEqual(result["prediction_interval_level"], 0.9)
        self.assertIsNotNone(result["predicted_groundwater_level_lower_m_bgl"])
        self.assertIsNotNone(result["predicted_groundwater_level_upper_m_bgl"])
        self.assertLessEqual(
            result["predicted_groundwater_level_lower_m_bgl"],
            result["predicted_groundwater_level_m_bgl"],
        )
        self.assertLessEqual(
            result["predicted_groundwater_level_m_bgl"],
            result["predicted_groundwater_level_upper_m_bgl"],
        )

    def test_interval_ordering_across_scenarios_and_near_zero_clamping(self) -> None:
        records = [
            {
                "district": "Pune",
                "month": 1,
                "season": "winter",
                "prev_reading_level_m": 0.4,
                "months_since_prev_reading": 1.0,
            },
            {
                "district": "Nagpur",
                "month": 5,
                "season": "pre_monsoon",
                "prev_reading_level_m": 11.2,
                "months_since_prev_reading": 3.0,
            },
            {
                "district": "Nashik",
                "month": 8,
                "season": "monsoon",
                "prev_reading_level_m": 4.8,
                "months_since_prev_reading": 2.0,
            },
            {
                "district": "UnknownDistrict",
                "month": 11,
                "season": "post_monsoon",
                "prev_reading_level_m": 8.0,
                "months_since_prev_reading": 4.0,
            },
        ]
        results = predict_groundwater_level_with_interval(
            records,
            preprocessor=self.preprocessor,
            model=self.model,
            calibration=self.calibration,
        )

        self.assertEqual(len(results), len(records))
        for item in results:
            point = item["predicted_groundwater_level_m_bgl"]
            lower = item["predicted_groundwater_level_lower_m_bgl"]
            upper = item["predicted_groundwater_level_upper_m_bgl"]
            self.assertGreaterEqual(lower, 0.0)
            self.assertLessEqual(lower, point)
            self.assertLessEqual(point, upper)

        # Direct boundary clamping verification for shallow predictions.
        low, high = compute_prediction_interval(1.0, self.calibration)
        self.assertEqual(low, 0.0)
        self.assertGreater(high, 1.0)

    def test_missing_calibration_artifact_raises_when_required(self) -> None:
        missing_path = Path(tempfile.gettempdir()) / "nonexistent_aquasense_cal_v1.json"
        if missing_path.exists():
            missing_path.unlink()

        with self.assertRaises(FileNotFoundError):
            load_v1_calibration(missing_path)

        sample = [
            {
                "district": "Pune",
                "month": 5,
                "season": "pre_monsoon",
                "prev_reading_level_m": 7.65,
                "months_since_prev_reading": 2.0,
            }
        ]
        with self.assertRaises(FileNotFoundError):
            predict_groundwater_level_with_interval(
                sample,
                preprocessor=self.preprocessor,
                model=self.model,
                calibration_path=missing_path,
                require_calibration=True,
            )

        degraded = predict_groundwater_level_with_interval(
            sample,
            preprocessor=self.preprocessor,
            model=self.model,
            calibration_path=missing_path,
            require_calibration=False,
        )[0]
        self.assertIsInstance(degraded["predicted_groundwater_level_m_bgl"], float)
        self.assertIsNone(degraded["predicted_groundwater_level_lower_m_bgl"])
        self.assertIsNone(degraded["predicted_groundwater_level_upper_m_bgl"])
        self.assertIsNone(degraded["prediction_interval_level"])

    def test_invalid_calibration_artifact_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            bad_path = Path(tmpdir) / "bad_cal.json"
            bad_path.write_text(
                json.dumps({"half_width_m": -1.5, "nominal_coverage": 0.9}),
                encoding="utf-8",
            )
            with self.assertRaises(ValueError):
                load_v1_calibration(bad_path)

            bad_path.write_text("{not valid json", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_v1_calibration(bad_path)

    def test_fastapi_predict_with_and_without_calibration(self) -> None:
        async def run_normal_api_check() -> api_main.PredictionResponse:
            async with api_main.lifespan(api_main.app):
                health = api_main.health()
                self.assertTrue(health["model_loaded"])
                self.assertTrue(health["calibration_loaded"])
                req = api_main.PredictionRequest(
                    district="Pune",
                    month=5,
                    season="pre_monsoon",
                    prev_reading_level_m=7.65,
                    months_since_prev_reading=2.0,
                )
                return api_main.predict(req)

        response = asyncio.run(run_normal_api_check())
        self.assertEqual(response.district, "Pune")
        self.assertEqual(response.model_version, "V1")
        self.assertEqual(response.prediction_type, "model_estimate")
        self.assertIsNotNone(response.predicted_groundwater_level_lower_m_bgl)
        self.assertIsNotNone(response.predicted_groundwater_level_upper_m_bgl)
        self.assertEqual(response.prediction_interval_level, 0.9)
        self.assertGreaterEqual(response.predicted_groundwater_level_lower_m_bgl, 0.0)
        self.assertLessEqual(
            response.predicted_groundwater_level_lower_m_bgl,
            response.predicted_groundwater_level_m_bgl,
        )
        self.assertLessEqual(
            response.predicted_groundwater_level_m_bgl,
            response.predicted_groundwater_level_upper_m_bgl,
        )

        async def run_missing_cal_api_check() -> tuple[dict, api_main.PredictionResponse]:
            with patch.object(api_main, "load_v1_calibration", side_effect=FileNotFoundError("missing")):
                async with api_main.lifespan(api_main.app):
                    health = api_main.health()
                    req = api_main.PredictionRequest(
                        district="Pune",
                        month=5,
                        season="pre_monsoon",
                        prev_reading_level_m=7.65,
                        months_since_prev_reading=2.0,
                    )
                    return health, api_main.predict(req)

        health_no_cal, resp_no_cal = asyncio.run(run_missing_cal_api_check())
        self.assertTrue(health_no_cal["model_loaded"])
        self.assertFalse(health_no_cal["calibration_loaded"])
        self.assertEqual(
            resp_no_cal.predicted_groundwater_level_m_bgl,
            response.predicted_groundwater_level_m_bgl,
        )
        self.assertIsNone(resp_no_cal.predicted_groundwater_level_lower_m_bgl)
        self.assertIsNone(resp_no_cal.predicted_groundwater_level_upper_m_bgl)
        self.assertIsNone(resp_no_cal.prediction_interval_level)


if __name__ == "__main__":
    unittest.main()
