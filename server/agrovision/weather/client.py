"""Open-Meteo hourly forecast adapter with a short in-process cache.

Coordinates are rounded to ~10 km and never stored or logged. A failed or malformed
upstream response raises :class:`WeatherUnavailable`; callers degrade to "no weather".
"""

from __future__ import annotations

import time
from threading import Lock

import httpx

API = "https://api.open-meteo.com/v1/forecast"
HOURLY = "temperature_2m,relative_humidity_2m,precipitation,wind_speed_10m"
TIMEOUT_SECONDS = 6
TTL_SECONDS = 900
PAST_DAYS = 14
FORECAST_DAYS = 3


class WeatherUnavailable(RuntimeError):
    """Open-Meteo did not answer with usable hourly data."""


_cache: dict[tuple[float, float], tuple[float, dict, int]] = {}
_lock = Lock()


def clear_cache() -> None:
    with _lock:
        _cache.clear()


def fetch_weather(lat: float, lon: float, *, now: float | None = None) -> tuple[dict, int]:
    """Return ``(hourly, utc_offset_seconds)`` for a rounded coordinate, cached for 15 minutes."""
    current = time.monotonic() if now is None else now
    key = (round(lat, 1), round(lon, 1))
    with _lock:
        cached = _cache.get(key)
        if cached is not None and current - cached[0] < TTL_SECONDS:
            return cached[1], cached[2]
    hourly, offset = _request(key)
    with _lock:
        _cache[key] = (current, hourly, offset)
    return hourly, offset


def _request(key: tuple[float, float]) -> tuple[dict, int]:
    lat, lon = key
    try:
        response = httpx.get(
            API,
            timeout=TIMEOUT_SECONDS,
            params={
                "latitude": lat,
                "longitude": lon,
                "hourly": HOURLY,
                "past_days": PAST_DAYS,
                "forecast_days": FORECAST_DAYS,
                "wind_speed_unit": "ms",
                "timezone": "auto",
            },
        )
        response.raise_for_status()
        data = response.json()
    except (httpx.HTTPError, ValueError) as exc:
        raise WeatherUnavailable("open-meteo request failed") from exc

    hourly = data.get("hourly")
    if not isinstance(hourly, dict) or not isinstance(hourly.get("temperature_2m"), list):
        raise WeatherUnavailable("open-meteo payload is missing hourly data")
    try:
        offset = int(data.get("utc_offset_seconds", 0))
    except (TypeError, ValueError) as exc:
        raise WeatherUnavailable("open-meteo returned an invalid utc offset") from exc
    return hourly, offset
