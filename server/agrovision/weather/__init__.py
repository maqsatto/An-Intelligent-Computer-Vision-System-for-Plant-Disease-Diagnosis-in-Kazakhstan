"""Weather risk layer: Open-Meteo -> facts -> rule evaluation.

One implementation shared by the API, the web demo and the Flutter client.
"""

from .client import WeatherUnavailable, clear_cache, fetch_weather
from .rules import evaluate, validate_rules
from .service import RULES_VERSION, analyze, assess, features

__all__ = [
    "RULES_VERSION",
    "WeatherUnavailable",
    "analyze",
    "assess",
    "clear_cache",
    "evaluate",
    "features",
    "fetch_weather",
    "validate_rules",
]
