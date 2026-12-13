"""Live server-mode smoke test: auth -> observation -> photo -> assessment -> feedback -> history.

Run against a real API + worker with a KZ bundle. Prints a JSON summary and exits 1 on failure.
"""

import json
import sys
import time
import uuid
from datetime import UTC, datetime
from pathlib import Path

import httpx

BASE = "http://127.0.0.1:8010"
SAMPLE = Path("webapp/static/samples/potato__late_blight.jpg")
EMAIL = f"live-check-{int(time.time())}@example.kz"
PASSWORD = "demo-password-123"


def main() -> int:
    client = httpx.Client(timeout=60.0)
    summary: dict = {}

    register = client.post(f"{BASE}/v1/auth/register", json={"email": EMAIL, "password": PASSWORD})
    if register.status_code == 409:
        register = client.post(f"{BASE}/v1/auth/login", json={"email": EMAIL, "password": PASSWORD})
    register.raise_for_status()
    token = register.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}
    summary["auth"] = "ok"

    catalog = client.get(f"{BASE}/v1/catalog", headers=headers)
    catalog.raise_for_status()
    crops = catalog.json()["crops"]
    potato = next(crop for crop in crops if crop["id"] == "potato")
    summary["catalog"] = {"crops": len(crops), "potato_can_assess": potato["can_assess"]}
    if not potato["can_assess"]:
        print(json.dumps({"error": "potato is not assessable", "catalog": summary["catalog"]}, ensure_ascii=False))
        return 1

    obs = client.post(
        f"{BASE}/v1/observations",
        headers=headers,
        json={
            "client_observation_id": str(uuid.uuid4()),
            "crop_id": "potato",
            "organ": "leaf",
            "captured_at": datetime.now(UTC).isoformat(),
            "notes": "live server-mode check",
            "field_season_id": None,
        },
    )
    obs.raise_for_status()
    observation = obs.json()
    summary["observation"] = {"id": observation["id"], "crop": observation["crop_id"]}

    photo = client.post(
        f"{BASE}/v1/observations/{observation['id']}/photos",
        headers=headers,
        files={"file": ("leaf.jpg", SAMPLE.read_bytes(), "image/jpeg")},
        data={"client_photo_id": str(uuid.uuid4()), "purpose": "primary"},
    )
    photo.raise_for_status()
    summary["photo"] = {"status": photo.json()["status"], "bytes": SAMPLE.stat().st_size}

    assessment = client.post(
        f"{BASE}/v1/assessments",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={"observation_id": observation["id"], "primary_photo_id": photo.json()["id"]},
    )
    assessment.raise_for_status()
    assessment_id = assessment.json()["id"]

    deadline = time.monotonic() + 240
    payload: dict = {}
    while time.monotonic() < deadline:
        current = client.get(f"{BASE}/v1/assessments/{assessment_id}", headers=headers)
        current.raise_for_status()
        payload = current.json()
        if payload["status"] in {"completed", "failed"}:
            break
        time.sleep(2)
    summary["assessment"] = {"id": assessment_id, "status": payload.get("status")}
    if payload.get("status") != "completed":
        summary["assessment"]["error"] = payload.get("error")
        print(json.dumps(summary, ensure_ascii=False, indent=2))
        return 1

    result = payload["result"]
    best = (result.get("candidates") or [result.get("prediction")])[0]
    summary["result"] = {
        "model_status": result.get("model_status"),
        "outcome": result.get("outcome"),
        "best_label": best.get("class_id"),
        "score": best.get("score"),
        "quality_flags": result.get("quality", {}).get("flags"),
        "model_version": payload["model"]["version"],
    }

    feedback = client.post(
        f"{BASE}/v1/assessments/{assessment_id}/feedback",
        headers=headers,
        json={"helpful": True, "suspected_error": False, "note": "live server-mode check"},
    )
    feedback.raise_for_status()
    summary["feedback"] = {"id": feedback.json().get("id"), "helpful": feedback.json().get("helpful")}

    history = client.get(f"{BASE}/v1/observations?limit=5", headers=headers)
    history.raise_for_status()
    items = history.json()["items"]
    summary["history"] = {
        "items": len(items),
        "contains_observation": any(item["id"] == observation["id"] for item in items),
    }

    model = client.get(f"{BASE}/v1/model", headers=headers)
    model.raise_for_status()
    info = model.json()
    summary["model_card"] = {"name": info["name"], "version": info["version"], "crops": len(info["crops"])}

    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0 if summary["history"]["contains_observation"] else 1


if __name__ == "__main__":
    sys.exit(main())
