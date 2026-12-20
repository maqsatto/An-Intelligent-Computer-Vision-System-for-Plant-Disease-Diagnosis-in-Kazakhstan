"""Assemble the weather-risk response used by every client.

Two horizons are analysed:

* current conditions — the past 48 hours plus the next 24 hours;
* a short season — the last 7 completed days, counted as favourable/not for each
  disease rule, plus 7- and 14-day rain totals.

The season pressure makes the layer an analysis rather than a thermometer: a dry
today after a wet week stays risky. Thresholds remain orientation values.
"""

from __future__ import annotations

from collections.abc import Mapping, Sequence
from datetime import UTC, datetime, timedelta
from statistics import mean

from .client import FORECAST_DAYS, PAST_DAYS, fetch_weather
from .rules import evaluate

RULES_VERSION = 3
SEASON_DAYS = 7
_LEVELS = {"low": 0, "medium": 1, "high": 2}


def _clean(values) -> list[float]:
    return [x for x in values if isinstance(x, (int, float)) and not isinstance(x, bool)]


def _series(hourly: Mapping, name: str) -> list:
    value = hourly.get(name)
    return value if isinstance(value, list) else []


def _current_index(hourly: Mapping, utc_offset: int, now: datetime) -> int:
    total = len(_series(hourly, "temperature_2m"))
    if total == 0:
        return 0
    local_hour = (now + timedelta(seconds=utc_offset)).hour
    return max(0, min(total - FORECAST_DAYS * 24 + local_hour, total))


def _day_stats(hourly: Mapping, start: int, stop: int) -> dict:
    start = max(start, 0)
    stop = max(stop, start)
    temperatures = _clean(_series(hourly, "temperature_2m")[start:stop])
    humidity = _clean(_series(hourly, "relative_humidity_2m")[start:stop])
    rain = _clean(_series(hourly, "precipitation")[start:stop])
    return {
        "t_mean": round(mean(temperatures), 1) if temperatures else None,
        "rh_mean": round(mean(humidity), 1) if humidity else None,
        "wet_hours": sum(1 for x in humidity if x >= 90),
        "rain_mm": round(sum(rain), 1) if rain else 0.0,
        "has_data": bool(temperatures),
    }


def analyze(hourly: Mapping, utc_offset: int, now: datetime | None = None) -> dict:
    """Return ``facts`` (48h/24h), ``history`` (7/14 days) and per-day stats."""
    now = now or datetime.now(UTC)
    index = _current_index(hourly, utc_offset, now)

    past = slice(max(index - 48, 0), index)
    nxt = slice(index, index + 24)
    temperatures = _clean(_series(hourly, "temperature_2m")[past])
    humidity = _clean(_series(hourly, "relative_humidity_2m")[past])
    rain_next = _clean(_series(hourly, "precipitation")[nxt])
    wind_next = _clean(_series(hourly, "wind_speed_10m")[nxt])

    facts = {
        "t_mean_48h": round(mean(temperatures), 1) if temperatures else None,
        "rh_mean_48h": round(mean(humidity), 1) if humidity else None,
        "wet_hours_48h": sum(1 for x in humidity if x >= 90),
        "rain_next_24h_mm": round(sum(rain_next), 1) if rain_next else None,
        "wind_max_next_24h_ms": round(max(wind_next), 1) if wind_next else None,
    }

    days = [
        _day_stats(hourly, index - day * 24, index - (day - 1) * 24)
        for day in range(SEASON_DAYS, 0, -1)
    ]
    complete_days = [day for day in days if day["has_data"]]
    rain_7d = _clean(_series(hourly, "precipitation")[max(index - 7 * 24, 0) : index])
    rain_14d = _clean(_series(hourly, "precipitation")[max(index - PAST_DAYS * 24, 0) : index])

    history = {
        "days": len(complete_days),
        "rain_7d_mm": round(sum(rain_7d), 1),
        "rain_14d_mm": round(sum(rain_14d), 1),
        "wet_days_7d": sum(1 for day in complete_days if day["rain_mm"] >= 1.0),
        "wet_hours_7d": sum(day["wet_hours"] for day in complete_days),
        "mean_t_7d": round(mean(day["t_mean"] for day in complete_days), 1) if complete_days else None,
    }

    local_now = now + timedelta(seconds=utc_offset)
    start_of_today = max(index - local_now.hour, 0)
    forecast = []
    for offset in range(FORECAST_DAYS):
        day = _day_stats(hourly, start_of_today + offset * 24, start_of_today + (offset + 1) * 24)
        day["date"] = (local_now + timedelta(days=offset)).date().isoformat()
        forecast.append(day)

    return {"facts": facts, "history": history, "days": days, "forecast": forecast, "index": index}


def features(hourly: Mapping, utc_offset: int, now: datetime | None = None) -> dict:
    """Backwards-compatible view: the current 48h/24h facts only."""
    return analyze(hourly, utc_offset, now)["facts"]


def _day_facts(day: Mapping) -> dict:
    return {
        "t_mean_48h": day.get("t_mean"),
        "rh_mean_48h": day.get("rh_mean"),
        "wet_hours_48h": day.get("wet_hours", 0),
        "rain_next_24h_mm": day.get("rain_mm"),
        "wind_max_next_24h_ms": None,
    }


def _season_pressure(condition: str, days: Sequence[Mapping], rules: Mapping) -> tuple[float, int, int]:
    """Share of completed days whose rule holds, e.g. 5 of 7."""
    complete = [day for day in days if day.get("has_data")]
    if not complete:
        return 0.0, 0, 0
    favourable = 0
    for day in complete:
        risk = evaluate(condition, _day_facts(day), rules)
        if risk is not None and risk["temperature_ok"] and risk["humidity_ok"]:
            favourable += 1
    return favourable / len(complete), favourable, len(complete)


def _level_from_pressure(pressure: float) -> str:
    if pressure >= 0.5:
        return "high"
    if pressure >= 0.25:
        return "medium"
    return "low"


def _combine(current: str, season: str) -> str:
    return current if _LEVELS[current] >= _LEVELS[season] else season


def assess(
    lat: float,
    lon: float,
    conditions: Sequence[str],
    rules: Mapping[str, Mapping],
    *,
    fetch=fetch_weather,
    now: datetime | None = None,
    crop: str | None = None,
) -> dict:
    hourly, offset = fetch(lat, lon)
    analysis = analyze(hourly, offset, now)
    facts = analysis["facts"]
    history = analysis["history"]
    days = analysis["days"]

    risks: dict = {}
    for condition in conditions:
        current = evaluate(condition, facts, rules)
        if current is None:
            continue
        pressure, favourable, total = _season_pressure(condition, days, rules)
        season_level = _level_from_pressure(pressure)
        risks[condition] = {
            **current,
            "current_level": current["level"],
            "level": _combine(current["level"], season_level),
            "season_pressure": round(pressure, 2),
            "favorable_days_7d": favourable,
            "days_with_data_7d": total,
        }

    rain = facts["rain_next_24h_mm"]
    wind = facts["wind_max_next_24h_ms"]
    forecast = []
    for day in analysis["forecast"]:
        day_facts = _day_facts(day)
        day_risks = {}
        for condition in conditions:
            risk = evaluate(condition, day_facts, rules)
            if risk is not None:
                day_risks[condition] = risk["level"]
        forecast.append(
            {
                "date": day["date"],
                "t_mean": day["t_mean"],
                "rh_mean": day["rh_mean"],
                "wet_hours": day["wet_hours"],
                "rain_mm": day["rain_mm"],
                "risks": day_risks,
            }
        )
    return {
        "source": "open-meteo",
        "fetched_at": (now or datetime.now(UTC)).isoformat(timespec="seconds"),
        "location": {"lat": round(lat, 1), "lon": round(lon, 1), "precision": 0.1},
        "crop": crop,
        "facts": facts,
        "history": history,
        "forecast": forecast,
        "risks": risks,
        "spray_ok": bool(rain is not None and rain < 1 and wind is not None and wind <= 5),
        "rules_version": RULES_VERSION,
        "experimental": True,
    }
