import httpx
import pytest
from agrovision.weather import client


@pytest.fixture(autouse=True)
def _clear():
    client.clear_cache()
    yield
    client.clear_cache()


def payload():
    return {
        "utc_offset_seconds": 18000,
        "hourly": {
            "temperature_2m": [1.0, 2.0],
            "relative_humidity_2m": [80, 81],
            "precipitation": [0.0, 0.0],
            "wind_speed_10m": [1.0, 2.0],
        },
    }


def test_cache_hit_avoids_second_request(monkeypatch):
    calls = []

    def fake_get(*args, **kwargs):
        calls.append(kwargs)
        return httpx.Response(200, json=payload(), request=httpx.Request("GET", client.API))

    monkeypatch.setattr(httpx, "get", fake_get)
    first, offset = client.fetch_weather(43.24, 76.94, now=1000.0)
    second, offset2 = client.fetch_weather(43.21, 76.94, now=1100.0)
    assert first == second and offset == offset2 == 18000
    assert len(calls) == 1
    assert calls[0]["params"]["latitude"] == 43.2


def test_cache_expires_after_ttl(monkeypatch):
    calls = []

    def fake_get(*args, **kwargs):
        calls.append(1)
        return httpx.Response(200, json=payload(), request=httpx.Request("GET", client.API))

    monkeypatch.setattr(httpx, "get", fake_get)
    client.fetch_weather(43.2, 76.9, now=1000.0)
    client.fetch_weather(43.2, 76.9, now=1000.0 + client.TTL_SECONDS + 1)
    assert len(calls) == 2


def test_transport_error_becomes_weather_unavailable(monkeypatch):
    def fake_get(*args, **kwargs):
        raise httpx.ConnectError("boom")

    monkeypatch.setattr(httpx, "get", fake_get)
    with pytest.raises(client.WeatherUnavailable):
        client.fetch_weather(43.2, 76.9)


def test_malformed_payload_becomes_weather_unavailable(monkeypatch):
    def fake_get(*args, **kwargs):
        return httpx.Response(200, json={"hourly": {}}, request=httpx.Request("GET", client.API))

    monkeypatch.setattr(httpx, "get", fake_get)
    with pytest.raises(client.WeatherUnavailable):
        client.fetch_weather(43.2, 76.9)


def test_http_error_status_becomes_weather_unavailable(monkeypatch):
    def fake_get(*args, **kwargs):
        return httpx.Response(503, json={}, request=httpx.Request("GET", client.API))

    monkeypatch.setattr(httpx, "get", fake_get)
    with pytest.raises(client.WeatherUnavailable):
        client.fetch_weather(43.2, 76.9)
