"""Lightweight verification tests for dynamic rainfall inference and FastAPI endpoints.

Run with:
    .\\.venv\\Scripts\\python.exe -m unittest backend.rainfall.test_rainfall -v
"""

from __future__ import annotations

import asyncio
import csv
import json
from pathlib import Path
import unittest

from backend.main import app
from backend.rainfall.predict import (
    RAINFALL_DIR,
    UnknownDistrictError,
    UnsupportedYearError,
    _classify_status,
    load_assets,
    predict_district_rainfall,
)


async def _asgi_request(method: str, path: str, body: dict | None = None) -> tuple[int, dict]:
    """Invoke the FastAPI ASGI app directly without requiring httpx or a live server."""
    raw_body = json.dumps(body).encode("utf-8") if body is not None else b""
    headers = [(b"host", b"testserver")]
    if body is not None:
        headers.append((b"content-type", b"application/json"))
        headers.append((b"content-length", str(len(raw_body)).encode("ascii")))

    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": method,
        "scheme": "http",
        "path": path,
        "raw_path": path.encode("ascii"),
        "query_string": b"",
        "headers": headers,
        "client": ("127.0.0.1", 12345),
        "server": ("testserver", 80),
    }

    sent_body = False
    status_code = 500
    response_chunks: list[bytes] = []

    async def receive():
        nonlocal sent_body
        if not sent_body:
            sent_body = True
            return {"type": "http.request", "body": raw_body, "more_body": False}
        return {"type": "http.disconnect"}

    async def send(message):
        nonlocal status_code
        if message["type"] == "http.response.start":
            status_code = message["status"]
        elif message["type"] == "http.response.body":
            response_chunks.append(message.get("body", b""))

    await app(scope, receive, send)
    payload = json.loads(b"".join(response_chunks).decode("utf-8"))
    return status_code, payload


def _request(method: str, path: str, body: dict | None = None) -> tuple[int, dict]:
    try:
        from fastapi.testclient import TestClient  # type: ignore

        with TestClient(app) as client:
            resp = client.request(method, path, json=body)
            return resp.status_code, resp.json()
    except RuntimeError:
        # TestClient requires httpx; fall back to direct ASGI with lifespan.
        async def _run():
            async with app.router.lifespan_context(app):
                return await _asgi_request(method, path, body)

        return asyncio.run(_run())


class RainfallInferenceTests(unittest.TestCase):
    def test_model_coefficients_and_assets_loaded(self):
        assets = load_assets()
        self.assertEqual(len(assets.districts), 36)
        self.assertEqual(len(assets.features), 10)
        self.assertEqual(len(assets.coefficients), 10)
        self.assertEqual(assets.data_min_year, 1991)
        self.assertEqual(assets.data_max_year, 2025)
        self.assertIn(2027, assets.supported_forecast_years)
        self.assertNotIn(2028, assets.supported_forecast_years)

    def test_pune_2027_reference_values(self):
        res = predict_district_rainfall("mh-pune", 2027)
        self.assertEqual(res["district"], "Pune")
        self.assertEqual(res["inference_mode"], "on_demand")
        self.assertEqual(res["prediction_type"], "seasonal_outlook")
        preds = [q["predicted_rainfall_mm"] for q in res["quarters"]]
        medians = [q["historical_median_mm"] for q in res["quarters"]]
        self.assertEqual(preds, [2.0, 539.6, 1791.3, 156.1])
        self.assertEqual(medians, [5.4, 399.0, 1616.8, 171.2])
        self.assertAlmostEqual(res["annual_predicted_rainfall_mm"], sum(preds), places=1)
        self.assertAlmostEqual(
            res["annual_historical_median_sum_mm"], sum(medians), places=1
        )
        expected_dev = round(((sum(preds) - sum(medians)) / sum(medians)) * 100.0, 1)
        self.assertEqual(res["deviation_percentage"], expected_dev)

    def test_all_144_estimates_parity_against_estimates_csv(self):
        estimates_path = Path(RAINFALL_DIR) / "estimates.csv"
        with estimates_path.open("r", encoding="utf-8", newline="") as handle:
            rows = list(csv.DictReader(handle))
        self.assertEqual(len(rows), 144)

        by_district: dict[str, list[float]] = {}
        for row in rows:
            by_district.setdefault(row["district_id"], []).append(float(row["ridge_mm"]))

        self.assertEqual(len(by_district), 36)
        max_diff = 0.0
        for district_id, expected_quarters in by_district.items():
            self.assertEqual(len(expected_quarters), 4)
            res = predict_district_rainfall(district_id, 2027)
            actual_quarters = [q["predicted_rainfall_mm"] for q in res["quarters"]]
            for actual, expected in zip(actual_quarters, expected_quarters):
                self.assertGreaterEqual(actual, 0.0)
                diff = abs(actual - expected)
                max_diff = max(max_diff, diff)
                self.assertLessEqual(
                    diff,
                    0.11,
                    f"Mismatch for {district_id}: actual={actual}, expected={expected}",
                )
        self.assertLessEqual(max_diff, 0.11)

    def test_invalid_district_and_unsupported_year(self):
        with self.assertRaises(UnknownDistrictError):
            predict_district_rainfall("mh-unknown", 2027)
        for bad_year in (2001, 2028, 2029, 2030):
            with self.assertRaises(UnsupportedYearError):
                predict_district_rainfall("mh-pune", bad_year)

    def test_historical_replay_labeling(self):
        res = predict_district_rainfall("mh-pune", 2025)
        self.assertEqual(res["prediction_type"], "historical_replay")
        self.assertEqual(res["inference_mode"], "on_demand")

    def test_status_classification_handles_none_safely(self):
        self.assertEqual(_classify_status(None), "baseline_unavailable")
        self.assertEqual(_classify_status(-10.1), "below_baseline")
        self.assertEqual(_classify_status(0.0), "near_baseline")
        self.assertEqual(_classify_status(10.1), "above_baseline")


class FastApiEndpointTests(unittest.TestCase):
    def test_groundwater_endpoints_preserved(self):
        status_root, root_body = _request("GET", "/")
        self.assertEqual(status_root, 200)
        self.assertIn("AquaSense", root_body["message"])

        status_health, health_body = _request("GET", "/health")
        self.assertEqual(status_health, 200)
        self.assertTrue(health_body["model_loaded"])

        status_gw, gw_body = _request(
            "POST",
            "/predict",
            {
                "district": "Pune",
                "month": 8,
                "season": "monsoon",
                "prev_reading_level_m": 6.11,
                "months_since_prev_reading": 3,
            },
        )
        self.assertEqual(status_gw, 200)
        self.assertEqual(gw_body["district"], "Pune")
        self.assertEqual(gw_body["model_version"], "V1")
        self.assertIsInstance(gw_body["predicted_groundwater_level_m_bgl"], float)

    def test_rainfall_health_districts_and_model_info(self):
        status_h, h = _request("GET", "/rainfall/health")
        self.assertEqual(status_h, 200)
        self.assertEqual(h["status"], "healthy")
        self.assertTrue(h["model_loaded"])
        self.assertTrue(h["historical_dataset_loaded"])
        self.assertEqual(h["supported_district_count"], 36)

        status_d, d = _request("GET", "/rainfall/districts")
        self.assertEqual(status_d, 200)
        self.assertEqual(d["count"], 36)
        self.assertEqual(len(d["districts"]), 36)

        status_m, m = _request("GET", "/rainfall/model-info")
        self.assertEqual(status_m, 200)
        self.assertEqual(m["model_version"], "rain-v1")
        self.assertEqual(m["mae_mm"], 87.77)
        self.assertEqual(m["rmse_mm"], 145.68)

    def test_rainfall_predict_and_error_codes(self):
        status_ok, ok_body = _request(
            "POST",
            "/rainfall/predict",
            {"district_id": "mh-pune", "year": 2027},
        )
        self.assertEqual(status_ok, 200)
        self.assertEqual(ok_body["district_id"], "mh-pune")
        self.assertEqual(ok_body["inference_mode"], "on_demand")
        self.assertEqual(len(ok_body["quarters"]), 4)
        self.assertEqual(
            [q["predicted_rainfall_mm"] for q in ok_body["quarters"]],
            [2.0, 539.6, 1791.3, 156.1],
        )

        status_404, _ = _request(
            "POST",
            "/rainfall/predict",
            {"district_id": "mh-invalid", "year": 2027},
        )
        self.assertEqual(status_404, 404)

        status_422, _ = _request(
            "POST",
            "/rainfall/predict",
            {"district_id": "mh-pune", "year": 2028},
        )
        self.assertEqual(status_422, 422)

        status_legacy, legacy_body = _request("GET", "/rainfall/mh-pune")
        self.assertEqual(status_legacy, 200)
        self.assertEqual(len(legacy_body["estimates"]), 4)


if __name__ == "__main__":
    unittest.main()
