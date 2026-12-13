"""Assemble the weather-risk response used by every client."""

from __future__ import annotations

from collections.abc import Mapping, Sequence
from datetime import UTC, datetime, timedelta
from statistics import mean

from .client import fetch_weather
from .rules import evaluate

RULES_VERSION = 1


def _clean(values) -> list[float]:
    return [x for x in values if isinstance(x, (int, float)) and not isinstance(x, bool)]


def features(hourly: Mapping, utc_offset: int, now: datetime | None = None) -> dict:
    """Past-48h means plus next-24h rain and wind. Missing series yield ``None``."""
    now = now or datetime.now(UTC)
    index = 48 + (now + timedelta(seconds=utc_offset)).hour
    past = slice(max(index - 48, 0), index)
    nxt = slice(index, index + 24)

    temperatures = _clean((hourly.get("temperature_2m") or [])[past])
    humidity = _clean((hourly.get("relative_humidity_2m") or [])[past])
    rain = _clean((hourly.get("precipitation") or [])[nxt])
    wind = _clean((hourly.get("wind_speed_10m") or [])[nxt])

    return {
        "t_mean_48h": round(mean(temperatures), 1) if temperatures else None,
        "rh_mean_48h": round(mean(humidity), 1) if humidity else None,
        "wet_hours_48h": sum(1 for x in humidity if x >= 90),
        "rain_next_24h_mm": round(sum(rain), 1) if rain else None,
        "wind_max_next_24h_ms": round(max(wind), 1) if wind else None,
    }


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
    facts = features(hourly, offset, now)
    risks = {condition: risk for condition in conditions if (risk := evaluate(condition, facts, rules))}
    rain = facts["rain_next_24h_mm"]
    wind = facts["wind_max_next_24h_ms"]
    return {
        "source": "open-meteo",
        "fetched_at": (now or datetime.now(UTC)).isoformat(timespec="seconds"),
        "location": {"lat": round(lat, 1), "lon": round(lon, 1), "precision": 0.1},
        "crop": crop,
        "facts": facts,
        "risks": risks,
        "spray_ok": bool(rain is not None and rain < 1 and wind is not None and wind <= 5),
        "rules_version": RULES_VERSION,
        "experimental": True,
    }
