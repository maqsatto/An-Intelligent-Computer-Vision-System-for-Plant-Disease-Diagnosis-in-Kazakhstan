from pathlib import Path

from agrovision.catalog import service
from agrovision.config import Settings

CLASSES = [
    "wheat__healthy",
    "wheat__stripe_rust",
    "sunflower__downy_mildew",
    "maize__common_rust",
    "potato__late_blight",
    "tomato__early_blight",
    "cucumber__powdery_mildew",
    "apple__scab",
    "grape__black_rot",
    "other__non_target",
]


class FakeBundle:
    directory = Path("fake-kz")
    manifest = {
        "version": "test-kz",
        "name": "test",
        "classes": CLASSES,
        "models": [{"file": "m.onnx", "temperature": 1.0, "weight": 1.0}],
    }

    def snapshot(self):
        return {
            "version": "test-kz",
            "artifact_sha256": "a" * 64,
            "preprocessing_version": "kz-rgb-256-224-v1",
            "decision_policy_version": "kz-web-v1",
        }

    def supports(self, crop_id, organ="leaf"):
        return organ == "leaf" and (crop_id == "auto" or crop_id in service.KZ_CROPS)


def test_kz_catalog_exposes_eight_crops_and_auto(monkeypatch, settings):
    monkeypatch.setattr(service, "active_kz_bundle", lambda _settings: FakeBundle())
    catalog = service.get_catalog(settings)
    ids = [item["id"] for item in catalog["crops"]]
    assert ids == ["auto", "wheat", "sunflower", "maize", "potato", "tomato", "cucumber", "apple", "grape"]
    assert all(item["can_assess"] for item in catalog["crops"])
    assert catalog["runtime_mode"] == "development"
    assert next(item for item in catalog["crops"] if item["id"] == "wheat")["classes"][0]["condition_id"] == "healthy"
    assert len(next(item for item in catalog["crops"] if item["id"] == "auto")["classes"]) == len(CLASSES)


def test_select_model_uses_kz_mode(monkeypatch, settings):
    monkeypatch.setattr(service, "active_kz_bundle", lambda _settings: FakeBundle())
    snapshot, path, mode, manifest = service.select_model(settings, "auto", "leaf")
    assert mode == "kz"
    assert path == "fake-kz"
    assert snapshot["version"] == "test-kz"
    assert manifest == FakeBundle.manifest


def test_select_model_still_rejects_unknown_organ(monkeypatch, settings):
    monkeypatch.setattr(service, "active_kz_bundle", lambda _settings: FakeBundle())
    try:
        service.select_model(settings, "wheat", "fruit")
    except Exception as exc:
        assert getattr(exc, "code", None) == "invalid_organ"
    else:
        raise AssertionError("unsupported organ was accepted")


def test_production_refuses_kz_bundle():
    try:
        Settings(
            _env_file=None,
            environment="production",
            download_secret="x" * 32,
            oidc_issuer="https://identity.example",
            oidc_jwks_url="https://identity.example/jwks",
            kz_bundle_dir="webapp/models/active",
        )
    except Exception as exc:
        assert "KZ" in str(exc) or "research" in str(exc)
    else:
        raise AssertionError("production accepted a research KZ bundle")
