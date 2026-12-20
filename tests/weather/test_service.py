from datetime import UTC, datetime

from agrovision.weather.service import analyze, assess, features

RULES = {
    "late_blight": {"t": [10, 25], "wet_hours": 11, "why": "cool and wet", "source": "TODO", "experimental": True},
    "septoria": {"t": [10, 25], "wet_hours": 10, "why": "rain splash", "source": "TODO", "experimental": True},
}
NOW = datetime(2026, 6, 1, 12, 0, tzinfo=UTC)  # index 48 + 12 = 60


def series(value, length=96):
    return [value] * length


def hourly(t=18.0, rh=92.0, rain=0.0, wind=3.0):
    length = (2 + 3) * 24
    return {
        "temperature_2m": series(t, length),
        "relative_humidity_2m": series(rh, length),
        "precipitation": series(rain, length),
        "wind_speed_10m": series(wind, length),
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


def two_weeks(t, rh, rain=0.0, wind=3.0):
    """14 past days + 3 forecast days of hourly data, matching the client request."""
    length = (14 + 3) * 24
    return {
        "temperature_2m": series(t, length),
        "relative_humidity_2m": series(rh, length),
        "precipitation": series(rain, length),
        "wind_speed_10m": series(wind, length),
    }


def test_analyze_reports_week_and_two_week_rain():
    data = two_weeks(18.0, 92.0)
    index = len(data["temperature_2m"]) - 3 * 24 + 12
    data["precipitation"] = [0.0] * len(data["temperature_2m"])
    for hour in range(index - 72, index):
        data["precipitation"][hour] = 1.0

    analysis = analyze(data, 0, NOW)
    assert analysis["history"]["days"] == 7
    assert analysis["history"]["rain_7d_mm"] == 72.0
    assert analysis["history"]["rain_14d_mm"] == 72.0
    assert analysis["history"]["wet_days_7d"] == 3


def test_week_of_favourable_days_raises_a_dry_today():
    data = two_weeks(18.0, 92.0)
    index = len(data["temperature_2m"]) - 3 * 24 + 12
    for hour in range(index - 48, index):
        data["relative_humidity_2m"][hour] = 40.0

    result = assess(43.2, 76.9, ["late_blight"], RULES, fetch=fake_fetch(data), now=NOW)
    risk = result["risks"]["late_blight"]
    assert risk["current_level"] == "medium", "today is dry: temperature fits, humidity does not"
    assert risk["favorable_days_7d"] == 5, "five completed days were cool and wet"
    assert risk["season_pressure"] == 0.71
    assert risk["level"] == "high", "a wet week keeps the seasonal risk high"
    assert result["history"]["days"] == 7


def test_dry_week_keeps_risk_low():
    data = two_weeks(18.0, 40.0)
    result = assess(43.2, 76.9, ["late_blight"], RULES, fetch=fake_fetch(data), now=NOW)
    risk = result["risks"]["late_blight"]
    assert risk["current_level"] == "medium"
    assert risk["favorable_days_7d"] == 0
    assert risk["level"] == "medium"


def test_forecast_has_three_days_with_daily_risks():
    data = two_weeks(18.0, 92.0)
    index = len(data["temperature_2m"]) - 3 * 24 + 12
    start_of_today = index - 12
    # Day after tomorrow is dry: temperature fits, humidity does not.
    for hour in range(start_of_today + 48, start_of_today + 72):
        data["relative_humidity_2m"][hour] = 40.0

    result = assess(43.2, 76.9, ["late_blight", "unknown_condition"], RULES, fetch=fake_fetch(data), now=NOW)
    forecast = result["forecast"]
    assert [day["date"] for day in forecast] == ["2026-06-01", "2026-06-02", "2026-06-03"]
    assert [day["risks"]["late_blight"] for day in forecast] == ["high", "high", "medium"]
    assert all("unknown_condition" not in day["risks"] for day in forecast)
    assert forecast[2]["wet_hours"] == 0
    assert forecast[0]["t_mean"] == 18.0
