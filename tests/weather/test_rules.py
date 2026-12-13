import pytest
from agrovision.weather.rules import evaluate, validate_rules

RULES = {
    "late_blight": {"t": [10, 25], "wet_hours": 11, "why": "cool and wet", "source": "TODO", "experimental": True},
    "powdery_mildew": {"t": [15, 27], "rh_mean": 60, "why": "warm and humid", "source": "TODO", "experimental": True},
}


def facts(t=20.0, rh=80.0, wet=12, rain=0.0, wind=3.0):
    return {
        "t_mean_48h": t,
        "rh_mean_48h": rh,
        "wet_hours_48h": wet,
        "rain_next_24h_mm": rain,
        "wind_max_next_24h_ms": wind,
    }


def test_high_when_temperature_and_humidity_hold():
    assert evaluate("late_blight", facts(), RULES)["level"] == "high"


def test_medium_when_only_temperature_holds():
    assert evaluate("late_blight", facts(wet=0), RULES)["level"] == "medium"


def test_low_when_neither_holds():
    assert evaluate("late_blight", facts(t=35.0, wet=0), RULES)["level"] == "low"


def test_unknown_condition_returns_none():
    assert evaluate("healthy", facts(), RULES) is None


def test_missing_temperature_returns_none():
    assert evaluate("late_blight", facts(t=None), RULES) is None


def test_rh_rule_uses_mean_humidity():
    assert evaluate("powdery_mildew", facts(t=20.0, rh=70.0), RULES)["level"] == "high"
    assert evaluate("powdery_mildew", facts(t=20.0, rh=40.0), RULES)["level"] == "medium"
    assert evaluate("powdery_mildew", facts(t=40.0, rh=40.0), RULES)["level"] == "low"


def test_rule_without_humidity_condition_is_rejected():
    with pytest.raises(ValueError):
        validate_rules({"scab": {"t": [6, 24], "why": "x"}})


def test_rule_with_bad_window_is_rejected():
    with pytest.raises(ValueError):
        validate_rules({"scab": {"t": [24, 6], "wet_hours": 9, "why": "x"}})


def test_real_knowledge_rules_are_valid():
    import json
    from pathlib import Path

    knowledge = json.loads(Path("webapp/knowledge.json").read_text(encoding="utf-8"))
    validate_rules(knowledge["risk_rules"])
    assert knowledge["risk_rules"]["late_blight"]["experimental"] is True
    assert knowledge["risk_rules"]["late_blight"]["source"]
