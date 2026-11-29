from pathlib import Path

from agrovision.app import create_app
from agrovision.catalog import service
from agrovision.schemas import AssessmentResult
from fastapi.testclient import TestClient


def test_knowledge_endpoint_returns_shared_russian_copy(client):
    response = client.get("/v1/knowledge")
    assert response.status_code == 200
    data = response.json()
    assert data["crops"]["wheat"] == "Пшеница"
    assert data["conditions"]["stripe_rust"]["name"]
    assert data["conditions"]["stripe_rust"]["actions"]


def test_model_endpoint_reports_missing_kz_bundle(client):
    response = client.get("/v1/model")
    assert response.status_code == 503
    assert response.json()["code"] == "model_unavailable"


def test_model_endpoint_uses_active_kz_bundle(client, monkeypatch):
    class FakeBundle:
        manifest = {"version": "test-kz", "name": "test", "classes": ["wheat__healthy", "other__non_target"]}
        classes = ["wheat__healthy", "other__non_target"]
        crops = ["wheat"]

        def model_info(self):
            return {
                "name": "test",
                "version": "test-kz",
                "architecture": "tiny",
                "trained_on": "fixture",
                "metrics": {"test": {"acc": 0.9}},
                "benchmark": [],
                "thresholds": {"confident": 0.9},
                "limitations": ["fixture"],
                "can_explain": True,
            }

    monkeypatch.setattr(service, "active_kz_bundle", lambda _settings: FakeBundle())
    response = client.get("/v1/model")
    assert response.status_code == 200
    data = response.json()
    assert data["version"] == "test-kz"
    assert data["crops"] == [
        {
            "id": "wheat",
            "name": "Пшеница",
            "conditions": [
                {
                    "label": "wheat__healthy",
                    "crop": "wheat",
                    "crop_name": "Пшеница",
                    "condition": "healthy",
                    "condition_name": "Здоровый лист",
                    "healthy": True,
                }
            ],
        }
    ]


def test_assessment_result_accepts_kz_fields():
    result = AssessmentResult.model_validate(
        {
            "outcome": "predicted",
            "reason_codes": ["research_model_unvalidated"],
            "prediction": {
                "class_id": "tomato__late_blight",
                "crop_id": "tomato",
                "condition_id": "late_blight",
                "score": 0.91,
                "score_kind": "calibrated_probability",
                "score_space": "crop_conditional",
            },
            "candidates": [],
            "quality": {"status": "warning", "flags": ["blurry"]},
            "next_action": "view_guidance",
            "model_status": "confident",
            "crop_mismatch": {"crop_id": "potato", "probability": 0.7},
            "attention_image": "data:image/jpeg;base64,abc",
        }
    )
    assert result.model_status == "confident"
    assert result.crop_mismatch.crop_id == "potato"
    assert result.attention_image.startswith("data:image/jpeg;base64,")


def test_knowledge_missing_returns_503(tmp_path):
    from agrovision.config import Settings

    settings = Settings(
        _env_file=None,
        environment="test",
        database_url="postgresql+psycopg://127.0.0.1:55432/agrovision_test",
        dev_predictor=True,
        dev_token_secret="test-token-secret-not-real-" * 2,
        download_secret="test-photo-secret-not-real-" * 2,
        storage_dir=tmp_path / "photos",
        knowledge_path=Path(tmp_path) / "missing.json",
    )
    app = create_app(settings)
    try:
        with TestClient(app) as client:
            response = client.get("/v1/knowledge")
        assert response.status_code == 503
    finally:
        app.state.engine.dispose()
