import io
import json
from pathlib import Path

import numpy as np
import onnx
import pytest
from agrovision_runtime.kz import (
    Classifier,
    KzPredictor,
    to_assessment,
    validate_kz_bundle,
)
from onnx import TensorProto, helper
from PIL import Image

CLASSES = [
    "wheat__healthy",
    "wheat__stripe_rust",
    "tomato__late_blight",
    "other__non_target",
]


def tiny_model(path: Path) -> None:
    weights = np.array(
        [[8, 0, -4, 0], [0, 8, -2, 0], [0, 0, 8, 0]], dtype=np.float32
    ).T
    image = helper.make_tensor_value_info("image", TensorProto.FLOAT, ["batch", 3, 224, 224])
    logits = helper.make_tensor_value_info("logits", TensorProto.FLOAT, ["batch", 4])
    cam = helper.make_tensor_value_info("cam", TensorProto.FLOAT, ["batch", 4, 2, 2])
    nodes = [
        helper.make_node("GlobalAveragePool", ["image"], ["pooled"]),
        helper.make_node("Flatten", ["pooled"], ["flat"], axis=1),
        helper.make_node("Gemm", ["flat", "w", "b"], ["logits"], transB=1),
        helper.make_node(
            "Constant",
            [],
            ["cam"],
            value=helper.make_tensor("cam_value", TensorProto.FLOAT, [1, 4, 2, 2], [0.0] * 16),
        ),
    ]
    graph = helper.make_graph(
        nodes,
        "tiny",
        [image],
        [logits, cam],
        [
            helper.make_tensor("w", TensorProto.FLOAT, [4, 3], weights.flatten().tolist()),
            helper.make_tensor("b", TensorProto.FLOAT, [4], [0, 0, 0, 2.0]),
        ],
    )
    model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 17)])
    model.ir_version = 9
    onnx.save(model, str(path))


@pytest.fixture()
def bundle_dir(tmp_path: Path) -> Path:
    tiny_model(tmp_path / "m.onnx")
    manifest = {
        "name": "tiny-kz",
        "version": "test-kz",
        "architecture": "tiny",
        "trained_on": "synthetic fixture",
        "classes": CLASSES,
        "models": [
            {"file": "m.onnx", "temperature": 1.0, "weight": 1.0},
            {"file": "m.onnx", "temperature": 1.0, "weight": 1.0},
        ],
        "thresholds": {
            "confident": 0.6,
            "uncertain": 0.35,
            "margin": 0.1,
            "evidence": 0.0,
            "evidence_low": 0.0,
            "other_class": 3,
            "other_threshold": 0.48,
        },
        "metrics": {"test": {"acc": 0.9}},
        "limitations": ["test fixture"],
    }
    (tmp_path / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    return tmp_path


def image(color: tuple[int, int, int]) -> bytes:
    stream = io.BytesIO()
    Image.new("RGB", (300, 260), color).save(stream, format="PNG")
    return stream.getvalue()


def test_validate_bundle_and_snapshot(bundle_dir: Path) -> None:
    bundle = validate_kz_bundle(bundle_dir)
    snapshot = bundle.snapshot()
    assert snapshot["version"] == "test-kz"
    assert snapshot["preprocessing_version"] == "kz-rgb-256-224-v1"
    assert snapshot["decision_policy_version"] == "kz-web-v1"
    assert snapshot == bundle.snapshot()
    assert bundle.supports("tomato")
    assert bundle.supports("auto")
    assert not bundle.supports("tomato", "fruit")


def test_classifier_returns_ranked_candidates(bundle_dir: Path) -> None:
    classifier = Classifier(validate_kz_bundle(bundle_dir))
    result = classifier.predict(image((0, 255, 0)))
    assert result["status"] in {"confident", "uncertain", "unrecognized"}
    assert len(result["top"]) == 3
    assert result["top"][0]["label"] in CLASSES
    assert result["top"][0]["probability"] >= result["top"][1]["probability"]


def test_predictor_maps_auto_result_to_assessment(bundle_dir: Path) -> None:
    predictor = KzPredictor(validate_kz_bundle(bundle_dir))
    result = predictor.predict(image((0, 255, 0)), "auto")
    assert result["model_status"] in {"confident", "uncertain", "unrecognized"}
    assert result["quality"]["status"] in {"passed", "warning"}
    assert result["prediction"] is None or result["prediction"]["condition_id"]
    assert "research_model_unvalidated" in result["reason_codes"]
    if result["outcome"] == "predicted":
        assert result["prediction"] is not None
        assert result["attention_image"].startswith("data:image/jpeg;base64,")


def test_selected_crop_restricts_candidates(bundle_dir: Path) -> None:
    predictor = KzPredictor(validate_kz_bundle(bundle_dir))
    result = predictor.predict(image((255, 0, 0)), "tomato")
    assert result["candidates"]
    assert all(c["crop_id"] == "tomato" for c in result["candidates"])


def test_selected_crop_mismatch_keeps_hypotheses_without_prediction(bundle_dir: Path) -> None:
    predictor = KzPredictor(validate_kz_bundle(bundle_dir))
    result = predictor.predict(image((0, 0, 255)), "wheat")
    assert result["outcome"] == "inconclusive"
    assert result["next_action"] == "select_supported_crop"
    assert result["prediction"] is None
    assert result["crop_mismatch"]["crop_id"] == "tomato"
    assert result["candidates"]
    assert all(c["crop_id"] == "wheat" for c in result["candidates"])


def test_to_assessment_maps_unrecognized_without_prediction() -> None:
    result = to_assessment(
        {
            "status": "unrecognized",
            "top": [{"label": "other__non_target", "probability": 0.8}],
            "crop_mismatch": None,
            "evidence": 0.2,
            "other_probability": 0.8,
            "quality_flags": ["blurry", "dark"],
            "latency_ms": 1.0,
        },
        "auto",
    )
    assert result["outcome"] == "unsupported_input"
    assert result["prediction"] is None
    assert result["candidates"] == []
    assert result["quality"] == {"status": "warning", "flags": ["blurry", "dark"]}
    assert "research_model_unvalidated" in result["reason_codes"]


def test_to_assessment_keeps_mismatch_hypotheses() -> None:
    result = to_assessment(
        {
            "status": "unrecognized",
            "reason": "crop_mismatch",
            "top": [
                {"label": "wheat__healthy", "probability": 0.4},
                {"label": "wheat__brown_rust", "probability": 0.3},
            ],
            "crop_mismatch": {"crop": "tomato", "probability": 0.9},
            "evidence": 0.1,
            "other_probability": 0.01,
            "quality_flags": [],
        },
        "wheat",
    )
    assert result["outcome"] == "inconclusive"
    assert result["prediction"] is None
    assert result["next_action"] == "select_supported_crop"
    assert result["candidates"]
    assert "crop_mismatch" in result["reason_codes"]


def test_to_assessment_maps_confident_and_mismatch() -> None:
    result = to_assessment(
        {
            "status": "confident",
            "top": [
                {"label": "tomato__late_blight", "probability": 0.91},
                {"label": "potato__late_blight", "probability": 0.04},
                {"label": "tomato__early_blight", "probability": 0.02},
            ],
            "crop_mismatch": {"crop": "potato", "probability": 0.7},
            "evidence": 0.8,
            "other_probability": 0.1,
            "quality_flags": [],
            "latency_ms": 1.0,
        },
        "tomato",
        "data:image/jpeg;base64,abc",
    )
    assert result["outcome"] == "predicted"
    assert result["prediction"]["condition_id"] == "late_blight"
    assert result["model_status"] == "confident"
    assert result["crop_mismatch"] == {"crop_id": "potato", "probability": 0.7}
    assert result["attention_image"] == "data:image/jpeg;base64,abc"
    assert result["reason_codes"] == ["research_model_unvalidated"]


def test_snapshot_changes_when_model_content_changes_at_same_size(bundle_dir: Path) -> None:
    before = validate_kz_bundle(bundle_dir).snapshot()
    model_path = bundle_dir / "m.onnx"
    payload = bytearray(model_path.read_bytes())
    payload[-1] ^= 1
    model_path.write_bytes(payload)
    after = validate_kz_bundle(bundle_dir).snapshot()
    assert before["artifact_sha256"] != after["artifact_sha256"]


def test_malformed_thresholds_are_rejected(bundle_dir: Path) -> None:
    manifest = json.loads((bundle_dir / "manifest.json").read_text(encoding="utf-8"))
    manifest["thresholds"] = []
    (bundle_dir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(ValueError):
        validate_kz_bundle(bundle_dir)


def test_missing_model_file_is_rejected(bundle_dir: Path) -> None:
    (bundle_dir / "m.onnx").unlink()
    with pytest.raises(ValueError):
        validate_kz_bundle(bundle_dir)


def test_geometry_failure_is_an_image_error(bundle_dir: Path, monkeypatch) -> None:
    import agrovision_runtime.kz as kz

    def reject(*_args, **_kwargs):
        raise kz.InputImageError("too many pixels")

    monkeypatch.setattr(kz, "validate_image_geometry", reject)
    with pytest.raises(kz.ImageError) as caught:
        kz.load_image(image((0, 255, 0)))
    assert str(caught.value) == "too_large"


def test_explain_returns_jpeg(bundle_dir: Path) -> None:
    classifier = Classifier(validate_kz_bundle(bundle_dir))
    result = classifier.explain(image((0, 255, 0)), "wheat__healthy")
    assert result["image"].startswith(b"\xff\xd8")
