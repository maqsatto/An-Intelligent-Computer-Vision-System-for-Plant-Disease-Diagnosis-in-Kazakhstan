"""Shared Russian crop/condition copy for the web and Android clients."""

import json
from pathlib import Path

from .errors import APIError


def load_knowledge(settings) -> dict:
    path = Path(settings.knowledge_path)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise APIError(503, "knowledge_unavailable", "Справочник культур временно недоступен.") from exc
    if not isinstance(data.get("crops"), dict) or not isinstance(data.get("conditions"), dict):
        raise APIError(503, "knowledge_unavailable", "Справочник культур повреждён.")
    return data
