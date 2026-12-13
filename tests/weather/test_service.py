from datetime import UTC, datetime

from agrovision.weather.service import assess, features

RULES = {
    "late_blight": {"t": [10, 25], "wet_hours": 11, "why": "cool and wet", "source": "TODO", "experimental": True},
    "septoria": {"t": [10, 25], "wet_hours": 10, "why": "rain splash", "source": "TODO", "experimental": True},
}
NOW = datetime(2026, 6, 1, 12, 0, tzinfo=UTC)  # index 48 + 12 = 60


def series(value, length=96):
    return [value] * length


def hourly(t=18.0, rh=92.0, rain=0.0, wind=3.0):
    return {
        "temperature_2m": series(t),
        "relative_humidity_2m": series(rh),
        "precipitation": series(rain),
        "wind_speed_10m": series(wind),
    }


def fake_fetch(payload):
    return lambda lat, lon: (payload, 0)


def test_features_use_past_48h_and_next_24h():
    facts = features(hourly(), 0, NOW)
    assert facts["t_mean_48h"] == 18.0
    assert facts["rh_mean_48h"] == 92.0
    assert facts["wet_hours_48h"] == 48
    assert facts["rain_next_24h_mm"] == 0.0
    assert facts["wind_max_next_24h_ms"] == 3.0


def test_features_return_none_for_missing_series():
    facts = features({}, 0, NOW)
    assert facts["t_mean_48h"] is None
    assert facts["wet_hours_48h"] == 0
    assert facts["rain_next_24h_mm"] is None


def test_assess_marks_high_risk_and_spray_window():
    result = assess(43.24, 76.95, ["late_blight", "healthy"], RULES, fetch=fake_fetch(hourly()), now=NOW)
    assert result["risks"]["late_blight"]["level"] == "high"
    assert "healthy" not in result["risks"]
    assert result["spray_ok"] is True
    assert result["location"] == {"lat": 43.2, "lon": 77.0, "precision": 0.1}
    assert result["source"] == "open-meteo"
    assert result["experimental"] is True


def test_spray_window_closed_by_wind_or_rain():
    windy = assess(43.2, 76.9, ["late_blight"], RULES, fetch=fake_fetch(hourly(wind=8.0)), now=NOW)
    rainy = assess(43.2, 76.9, ["late_blight"], RULES, fetch=fake_fetch(hourly(rain=4.0)), now=NOW)
    assert windy["spray_ok"] is False
    assert rainy["spray_ok"] is False


def test_crop_is_copied_when_given():
    result = assess(43.2, 76.9, ["late_blight"], RULES, fetch=fake_fetch(hourly()), now=NOW, crop="potato")
    assert result["crop"] == "potato"
