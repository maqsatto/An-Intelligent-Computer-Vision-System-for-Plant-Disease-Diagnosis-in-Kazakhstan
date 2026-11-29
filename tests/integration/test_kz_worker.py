import hashlib
import io
import json
import multiprocessing as mp
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import onnx
from agrovision.assessments.predictor import _serve
from agrovision.photos.storage import LocalImageStore
from agrovision_runtime.kz import validate_kz_bundle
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
    graph = helper.make_graph(
        [
            helper.make_node("GlobalAveragePool", ["image"], ["pooled"]),
            helper.make_node("Flatten", ["pooled"], ["flat"], axis=1),
            helper.make_node("Gemm", ["flat", "w", "b"], ["logits"], transB=1),
            helper.make_node(
                "Constant",
                [],
                ["cam"],
                value=helper.make_tensor("cam_value", TensorProto.FLOAT, [1, 4, 2, 2], [0.0] * 16),
            ),
        ],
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


def make_bundle(tmp_path: Path) -> Path:
    tiny_model(tmp_path / "m.onnx")
    manifest = {
        "name": "tiny-kz",
        "version": "test-kz",
        "architecture": "tiny",
        "classes": CLASSES,
        "models": [{"file": "m.onnx", "temperature": 1.0, "weight": 1.0}],
        "thresholds": {
            "confident": 0.6,
            "uncertain": 0.3,
            "margin": 0.1,
            "evidence": 0.0,
            "evidence_low": 0.0,
            "other_class": 3,
            "other_threshold": 0.48,
        },
    }
    (tmp_path / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    return tmp_path


def image_bytes() -> bytes:
    stream = io.BytesIO()
    Image.new("RGB", (300, 260), (0, 255, 0)).save(stream, format="PNG")
    return stream.getvalue()


def claim_for(bundle_dir: Path, content: bytes):
    bundle = validate_kz_bundle(bundle_dir)
    return SimpleNamespace(
        job_id="job",
        assessment_id="assessment",
        observation_id="observation",
        token="token",
        attempt=1,
        object_key="leaf.jpg",
        photo_sha256=hashlib.sha256(content).hexdigest(),
        crop_id="auto",
        organ="leaf",
        model=bundle.snapshot(),
        model_mode="kz",
        bundle_path=str(bundle_dir),
        bundle_manifest=bundle.manifest,
    )


def test_worker_runs_pinned_kz_claim_and_rejects_wrong_digest(tmp_path):
    bundle_dir = make_bundle(tmp_path)
    content = image_bytes()
    store = LocalImageStore(tmp_path / "photos")
    store.put("leaf.jpg", content)
    settings = SimpleNamespace(
        environment="test",
        dev_predictor=False,
        storage_dir=tmp_path / "photos",
    )
    context = mp.get_context("spawn")
    parent, child = context.Pipe()
    process = context.Process(target=_serve, args=(child, settings))
    process.start()
    child.close()
    try:
        parent.send(claim_for(bundle_dir, content))
        assert parent.poll(30), "worker did not answer"
        kind, result = parent.recv()
        assert kind == "ok"
        assert result["outcome"] in {"predicted", "inconclusive"}
        assert "research_model_unvalidated" in result["reason_codes"]

        bad = claim_for(bundle_dir, content)
        bad.photo_sha256 = "0" * 64
        parent.send(bad)
        assert parent.poll(30)
        assert parent.recv() == ("error", "invalid_input", False)

        changed = claim_for(bundle_dir, content)
        changed.model = {**changed.model, "artifact_sha256": "0" * 64}
        parent.send(changed)
        assert parent.poll(30)
        assert parent.recv() == ("error", "bundle_mismatch", False)
    finally:
        try:
            parent.send(None)
        except (BrokenPipeError, EOFError, OSError):
            pass
        process.join(timeout=10)
        if process.is_alive():
            process.kill()
            process.join(timeout=5)
