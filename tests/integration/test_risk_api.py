import pytest
from agrovision.app import create_app
from agrovision.catalog import service as catalog_service
from agrovision.config import Settings
from agrovision.weather.client import WeatherUnavailable
from fastapi.testclient import TestClient

RESULT = {
    "source": "open-meteo",
    "fetched_at": "2026-12-13T09:00:00+00:00",
    "location": {"lat": 43.2, "lon": 77.0, "precision": 0.1},
    "crop": "potato",
    "facts": {
        "t_mean_48h": 18.4,
        "rh_mean_48h": 72.1,
        "wet_hours_48h": 6,
        "rain_next_24h_mm": 0.4,
        "wind_max_next_24h_ms": 3.8,
    },
    "risks": {
        "late_blight": {
            "level": "medium",
            "temperature_ok": True,
            "humidity_ok": False,
            "why": "cool and wet",
            "source": "TODO",
            "experimental": True,
        }
    },
    "spray_ok": True,
    "rules_version": 1,
    "experimental": True,
}


class FakeBundle:
    classes = ["potato__late_blight", "potato__healthy", "wheat__healthy"]
    crops = ["potato", "wheat"]

    def supports(self, crop, organ):
        return organ == "leaf" and crop in self.crops


@pytest.fixture
def client():
    settings = Settings(
        _env_file=None,
        environment="test",
        dev_token_secret="t" * 40,
        download_secret="d" * 40,
    )
    app = create_app(settings)
    with TestClient(app) as test_client:
        yield test_client


def test_risk_returns_weather_and_rules(client, monkeypatch):
    monkeypatch.setattr(catalog_service, "active_kz_bundle", lambda _settings: FakeBundle())
    calls = {}

    def fake_assess(lat, lon, conditions, rules, **kwargs):
        calls["conditions"] = conditions
        return RESULT

    monkeypatch.setattr("agrovision.weather.service.assess", fake_assess)
    response = client.get("/v1/risk", params={"lat": 43.24, "lon": 76.95, "crop": "potato"})
    assert response.status_code == 200
    body = response.json()
    assert body["risks"]["late_blight"]["level"] == "medium"
    assert body["facts"]["wet_hours_48h"] == 6
    assert body["experimental"] is True
    assert calls["conditions"] == ["late_blight", "healthy"]


def test_risk_rejects_unknown_crop(client, monkeypatch):
    monkeypatch.setattr(catalog_service, "active_kz_bundle", lambda _settings: FakeBundle())
    response = client.get("/v1/risk", params={"lat": 43.2, "lon": 76.9, "crop": "banana"})
    assert response.status_code == 422
    assert response.json()["code"] == "unknown_crop"


def test_risk_requires_kz_model(client, monkeypatch):
    monkeypatch.setattr(catalog_service, "active_kz_bundle", lambda _settings: None)
    response = client.get("/v1/risk", params={"lat": 43.2, "lon": 76.9, "crop": "potato"})
    assert response.status_code == 503
    assert response.json()["code"] == "model_unavailable"


def test_risk_reports_weather_outage(client, monkeypatch):
    monkeypatch.setattr(catalog_service, "active_kz_bundle", lambda _settings: FakeBundle())

    def unavailable(*args, **kwargs):
        raise WeatherUnavailable("down")

    monkeypatch.setattr("agrovision.weather.service.assess", unavailable)
    response = client.get("/v1/risk", params={"lat": 43.2, "lon": 76.9, "crop": "potato"})
    assert response.status_code == 503
    assert response.json()["code"] == "weather_unavailable"


def test_knowledge_includes_risk_rules(client, monkeypatch):
    monkeypatch.setattr(catalog_service, "active_kz_bundle", lambda _settings: FakeBundle())
    response = client.get("/v1/knowledge")
    assert response.status_code == 200
    body = response.json()
    assert body["conditions"]["late_blight"]["name"]
    assert body["risk_rules"]["late_blight"]["experimental"] is True


@pytest.mark.parametrize("params", [{"lat": 91, "lon": 76.9}, {"lat": 43.2, "lon": 181}])
def test_risk_rejects_out_of_range_coordinates(client, params):
    response = client.get("/v1/risk", params={**params, "crop": "potato"})
    assert response.status_code == 422
