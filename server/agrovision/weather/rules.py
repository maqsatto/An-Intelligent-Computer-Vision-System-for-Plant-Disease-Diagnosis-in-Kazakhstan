"""Pure weather-risk evaluation: facts + rule -> risk. No I/O, no HTTP, no Flutter/DB."""

from __future__ import annotations

from collections.abc import Mapping

LEVELS = ("low", "medium", "high")


def validate_rules(rules: Mapping[str, object]) -> None:
    """Fail closed on a malformed rule table; called when knowledge is loaded."""
    if not isinstance(rules, Mapping):
        raise ValueError("risk_rules must be an object")
    for condition, rule in rules.items():
        if not isinstance(rule, Mapping):
            raise ValueError(f"risk rule {condition!r} must be an object")
        window = rule.get("t")
        if (
            not isinstance(window, (list, tuple))
            or len(window) != 2
            or not all(isinstance(x, (int, float)) and not isinstance(x, bool) for x in window)
            or window[0] > window[1]
        ):
            raise ValueError(f"risk rule {condition!r} needs t=[lo, hi]")
        if "wet_hours" not in rule and "rh_mean" not in rule:
            raise ValueError(f"risk rule {condition!r} needs wet_hours or rh_mean")
        if not rule.get("why"):
            raise ValueError(f"risk rule {condition!r} needs why")


def evaluate(condition: str, facts: Mapping[str, float | None], rules: Mapping[str, Mapping]) -> dict | None:
    """Return the risk block for one condition, or None when there is no rule or no temperature."""
    rule = rules.get(condition)
    if rule is None:
        return None
    temperature = facts.get("t_mean_48h")
    if temperature is None:
        return None
    low, high = rule["t"]
    temperature_ok = low <= temperature <= high
    if "wet_hours" in rule:
        humidity_ok = (facts.get("wet_hours_48h") or 0) >= rule["wet_hours"]
    else:
        humidity_ok = (facts.get("rh_mean_48h") or 0) >= rule["rh_mean"]
    level = "high" if temperature_ok and humidity_ok else "medium" if temperature_ok or humidity_ok else "low"
    return {
        "level": level,
        "temperature_ok": temperature_ok,
        "humidity_ok": humidity_ok,
        "why": rule["why"],
        "source": rule.get("source"),
        "experimental": bool(rule.get("experimental", True)),
    }
