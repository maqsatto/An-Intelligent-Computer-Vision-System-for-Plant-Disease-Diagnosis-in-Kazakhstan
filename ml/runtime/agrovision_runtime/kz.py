"""Research-only KZ-agrosector ensemble bundle and web-compatible inference.

The web demo and the Android worker share this module so preprocessing, class
ordering, thresholds and attention maps cannot drift between clients.
"""

from __future__ import annotations

import base64
import hashlib
import io
import json
import time
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps

from . import InputImageError, validate_image_geometry

RES = 224
SHORT = 256
MAX_SOURCE_PIXELS = 20_000_000


class ImageError(InputImageError):
    pass


class KzBundleError(ValueError):
    pass


def _sha(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


_DIGEST_CACHE: dict[tuple, str] = {}


def _file_digest(path: Path) -> bytes:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.digest()


def _artifact_digest(directory: Path, manifest_bytes: bytes, members: list[dict]) -> str:
    files = []
    for member in members:
        path = (directory / member["file"]).resolve()
        stat = path.stat()
        files.append((str(path), stat.st_size, stat.st_mtime_ns))
    key = (str(directory), _sha(manifest_bytes), tuple(files))
    if key not in _DIGEST_CACHE:
        digest = hashlib.sha256(manifest_bytes)
        for path, _, _ in files:
            digest.update(_file_digest(Path(path)))
        _DIGEST_CACHE[key] = digest.hexdigest()
    return _DIGEST_CACHE[key]


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise KzBundleError(message)


def _session(path: Path) -> ort.InferenceSession:
    options = ort.SessionOptions()
    options.intra_op_num_threads = 4
    options.inter_op_num_threads = 1
    return ort.InferenceSession(str(path), sess_options=options, providers=["CPUExecutionProvider"])


@dataclass(frozen=True)
class KzBundle:
    directory: Path
    manifest: dict
    digest: str = field(default="", compare=False)

    @property
    def classes(self) -> list[str]:
        return list(self.manifest["classes"])

    @property
    def crops(self) -> list[str]:
        return sorted({label.split("__", 1)[0] for label in self.classes if "__" in label})

    def supports(self, crop_id: str, organ: str = "leaf") -> bool:
        return organ == "leaf" and (crop_id == "auto" or crop_id in self.crops)

    def snapshot(self) -> dict:
        return {
            "version": self.manifest["version"],
            "artifact_sha256": self.digest,
            "preprocessing_version": "kz-rgb-256-224-v1",
            "decision_policy_version": "kz-web-v1",
        }

    def model_info(self) -> dict:
        return {
            "name": self.manifest["name"],
            "version": self.manifest["version"],
            "architecture": self.manifest.get("architecture", ""),
            "trained_on": self.manifest.get("trained_on"),
            "metrics": self.manifest.get("metrics"),
            "benchmark": self.manifest.get("benchmark"),
            "thresholds": self.manifest["thresholds"],
            "limitations": self.manifest.get("limitations", []),
            "can_explain": True,
        }


def validate_kz_bundle(directory: Path) -> KzBundle:
    directory = Path(directory).resolve()
    try:
        manifest = json.loads((directory / "manifest.json").read_text(encoding="utf-8"))
        _require(isinstance(manifest.get("name"), str) and manifest["name"], "missing model name")
        _require(isinstance(manifest.get("version"), str) and manifest["version"], "missing version")
        classes = manifest["classes"]
        _require(
            isinstance(classes, list) and len(classes) >= 2 and len(set(classes)) == len(classes),
            "classes must be unique",
        )
        _require(
            all(isinstance(x, str) and "__" in x for x in classes),
            "classes must use crop__condition identifiers",
        )
        thresholds = manifest["thresholds"]
        _require(isinstance(thresholds, dict), "thresholds must be an object")
        thresholds.setdefault("other_threshold", 0.5)
        other = thresholds["other_class"]
        _require(type(other) is int and 0 <= other < len(classes), "invalid other class")
        for key in ("confident", "uncertain", "margin", "evidence", "evidence_low", "other_threshold"):
            value = thresholds[key]
            _require(type(value) in (int, float) and 0 <= value <= 1, f"invalid threshold {key}")
        _require(thresholds["confident"] >= thresholds["uncertain"], "invalid threshold order")
        models = manifest["models"]
        _require(isinstance(models, list) and models, "missing models")
        _require(
            all(isinstance(member, dict) and isinstance(member.get("file"), str) for member in models),
            "model members require a file",
        )
        manifest_bytes = json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode()
        for member in models:
            path = (directory / member["file"]).resolve()
            _require(path.is_relative_to(directory), "model path escapes bundle")
            _require(path.is_file(), f"missing model file: {member['file']}")
            _require(type(member.get("temperature", 1.0)) in (int, float), "invalid temperature")
            _require(member.get("temperature", 1.0) > 0, "invalid temperature")
            _require(type(member.get("weight", 1.0)) in (int, float), "invalid weight")
            _require(member.get("weight", 1.0) >= 0, "invalid weight")
        digest = _artifact_digest(directory, manifest_bytes, models)
    except KeyError as exc:
        raise KzBundleError(f"invalid KZ bundle: missing {exc}") from exc
    except (OSError, TypeError, json.JSONDecodeError) as exc:
        raise KzBundleError(f"invalid KZ bundle: {exc}") from exc
    return KzBundle(directory=directory, manifest=manifest, digest=digest)


def load_image(data: bytes) -> tuple[np.ndarray, dict]:
    """Return (1,3,224,224) float32 in [0,1] plus quality statistics."""
    try:
        with Image.open(io.BytesIO(data)) as probe:
            validate_image_geometry(*probe.size, SHORT, max_source_pixels=MAX_SOURCE_PIXELS)
            image = ImageOps.exif_transpose(probe).convert("RGB")
    except InputImageError as exc:
        raise ImageError("too_large") from exc
    except Exception as exc:  # noqa: BLE001
        raise ImageError("not_an_image") from exc
    width, height = image.size
    if min(width, height) < 64:
        raise ImageError("too_small")
    scale = SHORT / min(width, height)
    resized = image.resize((max(SHORT, round(width * scale)), max(SHORT, round(height * scale))), Image.BILINEAR)
    w, h = resized.size
    left, top = (w - RES) // 2, (h - RES) // 2
    crop = resized.crop((left, top, left + RES, top + RES))
    arr = np.asarray(crop, dtype=np.float32) / 255.0
    gray = arr.mean(axis=2)
    lap = gray[:-2, 1:-1] + gray[2:, 1:-1] + gray[1:-1, :-2] + gray[1:-1, 2:] - 4 * gray[1:-1, 1:-1]
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    vegetation = float(((g > r * 0.95) & (g > b * 1.05)).mean())
    stats = {
        "sharpness": float(lap.var()),
        "brightness": float(gray.mean()),
        "vegetation": vegetation,
        "min_side": int(min(width, height)),
    }
    return arr.transpose(2, 0, 1)[None], stats


def quality_flags(stats: dict) -> list[str]:
    flags = []
    if stats["sharpness"] < 4e-4:
        flags.append("blurry")
    if stats["brightness"] < 0.18:
        flags.append("dark")
    if stats["brightness"] > 0.88:
        flags.append("overexposed")
    if stats["min_side"] < 224:
        flags.append("low_resolution")
    if stats["vegetation"] < 0.08:
        flags.append("no_vegetation")
    return flags


def softmax(x: np.ndarray) -> np.ndarray:
    x = x - x.max(axis=-1, keepdims=True)
    e = np.exp(x)
    return e / e.sum(axis=-1, keepdims=True)


class Classifier:
    """Web-demo classifier. Accepts a validated bundle or a directory path."""

    def __init__(self, bundle: KzBundle | Path):
        self.bundle = bundle if isinstance(bundle, KzBundle) else validate_kz_bundle(bundle)
        self.manifest = self.bundle.manifest
        self.classes = self.bundle.classes
        self.crops = [c.split("__", 1)[0] for c in self.classes]
        self.members = []
        for member in self.manifest["models"]:
            session = _session(self.bundle.directory / member["file"])
            self.members.append(
                (
                    session,
                    session.get_inputs()[0].name,
                    member.get("temperature", 1.0),
                    member.get("weight", 1.0),
                )
            )
        self.thresholds = self.manifest["thresholds"]
        self.can_explain = any(len(session.get_outputs()) > 1 for session, *_ in self.members)
        self.warm()

    def warm(self) -> None:
        values = np.zeros((1, 3, RES, RES), dtype=np.float32)
        for session, name, _, _ in self.members:
            session.run(None, {name: values})

    def probabilities(self, x: np.ndarray, tta: bool = True) -> np.ndarray:
        batch = np.concatenate([x, x[..., ::-1]], axis=0) if tta else x
        batch = np.ascontiguousarray(batch, dtype=np.float32)
        total, weight = 0.0, 0.0
        for session, name, temperature, w in self.members:
            logits = session.run(None, {name: batch})[0]
            total = total + w * softmax(logits / temperature).mean(axis=0)
            weight += w
        return total / weight

    def predict(self, data: bytes, crop: str | None = None, top_k: int = 3) -> dict:
        started = time.perf_counter()
        x, stats = load_image(data)
        full = self.probabilities(x)
        thresholds = self.thresholds
        other = thresholds.get("other_class", -1)
        p_other = float(full[other]) if other >= 0 else 0.0
        diagnosable = np.array([i != other for i in range(len(self.classes))])
        diag = np.where(diagnosable, full, 0.0)
        global_top = int(diag.argmax())
        mismatch = None
        if crop:
            mask = np.array([c == crop for c in self.crops]) & diagnosable
            if not mask.any():
                raise ImageError("unknown_crop")
            crop_mass = float(full[mask].sum())
            probs = np.where(mask, diag, 0.0)
            probs = probs / max(probs.sum(), 1e-9)
            if self.crops[global_top] != crop and diag[global_top] >= 0.6:
                mismatch = {"crop": self.crops[global_top], "probability": float(diag[global_top])}
            evidence = crop_mass
        else:
            probs = diag
            evidence = 1.0 - p_other
            mask = diagnosable
        valid = np.where(mask)[0]
        order = valid[np.argsort(-probs[valid])[:top_k]]
        top = [{"label": self.classes[i], "probability": float(probs[i])} for i in order]
        p1 = float(probs[order[0]])
        p2 = float(probs[order[1]]) if len(order) > 1 else 0.0
        if p_other >= thresholds.get("other_threshold", 0.5):
            status, reason = "unrecognized", "other_class"
        elif evidence < thresholds["evidence_low"]:
            status, reason = "unrecognized", "crop_mismatch" if mismatch else "weak_evidence"
        elif p1 >= thresholds["confident"] and (p1 - p2) >= thresholds["margin"] and evidence >= thresholds["evidence"]:
            status, reason = "confident", None
        elif p1 >= thresholds["uncertain"]:
            status, reason = "uncertain", "low_confidence"
        else:
            status, reason = "unrecognized", "crop_mismatch" if mismatch else "weak_evidence"
        return {
            "status": status,
            "reason": reason,
            "top": top,
            "crop_hint": crop,
            "crop_mismatch": mismatch,
            "evidence": evidence,
            "other_probability": p_other,
            "quality_flags": quality_flags(stats),
            "latency_ms": round((time.perf_counter() - started) * 1000, 1),
        }

    def explain(self, data: bytes, label: str) -> dict:
        """Class activation map from the first ensemble member that exports one."""
        x, _ = load_image(data)
        target = self.classes.index(label)
        for session, name, _, _ in self.members:
            if len(session.get_outputs()) > 1:
                cam = session.run(None, {name: np.ascontiguousarray(x, dtype=np.float32)})[1][0, target]
                break
        else:
            raise ImageError("explain_unavailable")
        cam = np.maximum(cam, 0)
        cam = cam / max(float(cam.max()), 1e-6)
        heat = np.asarray(
            Image.fromarray((cam * 255).astype(np.uint8)).resize((RES, RES), Image.BICUBIC),
            dtype=np.float32,
        ) / 255
        heat = np.clip((heat - 0.25) / 0.75, 0, 1)
        rgb = (x[0].transpose(1, 2, 0) * 255).astype(np.uint8).astype(np.float32)
        color = np.stack(
            [
                255 * np.clip(heat * 2, 0, 1),
                255 * np.clip(2 - heat * 2, 0, 1) * np.clip(heat * 3, 0, 1),
                30 * np.ones_like(heat),
            ],
            axis=2,
        )
        alpha = np.clip(heat * 1.2, 0, 0.7)[..., None]
        overlay = (rgb * (1 - alpha) + color * alpha).clip(0, 255).astype(np.uint8)
        buffer = io.BytesIO()
        Image.fromarray(overlay).save(buffer, "JPEG", quality=88)
        return {"image": buffer.getvalue()}


def _empty_result() -> dict:
    return {
        "outcome": "inconclusive",
        "reason_codes": [],
        "prediction": None,
        "candidates": [],
        "quality": {"status": "not_assessed", "flags": []},
        "next_action": "consult_expert",
    }


def to_assessment(result: dict, crop_id: str, attention_image: str | None = None) -> dict:
    assessment = _empty_result()
    status = result["status"]
    flags = list(result.get("quality_flags") or [])
    assessment["quality"] = {"status": "warning" if flags else "passed", "flags": flags}
    assessment["model_status"] = status
    assessment["attention_image"] = attention_image
    mismatch = result.get("crop_mismatch")
    if mismatch:
        assessment["crop_mismatch"] = {"crop_id": mismatch["crop"], "probability": mismatch["probability"]}
    space = "global_joint" if crop_id == "auto" else "crop_conditional"
    top = result.get("top") or []
    candidates = [
        {
            "class_id": item["label"],
            "crop_id": item["label"].split("__", 1)[0],
            "condition_id": item["label"].split("__", 1)[1],
            "score": item["probability"],
            "score_kind": "calibrated_probability",
            "score_space": space,
        }
        for item in top
    ]
    if status == "confident" and candidates:
        assessment.update(
            outcome="predicted",
            reason_codes=["research_model_unvalidated"],
            prediction=candidates[0],
            candidates=candidates,
            next_action="view_guidance",
        )
    elif status == "uncertain" and candidates:
        codes = ["low_confidence"]
        if mismatch:
            codes.append("crop_mismatch")
        assessment.update(
            outcome="inconclusive",
            reason_codes=[*codes, "research_model_unvalidated"],
            candidates=candidates,
            next_action="select_supported_crop" if mismatch else "consult_expert",
        )
    elif status == "unrecognized":
        other = result.get("reason") == "other_class" or (
            result.get("reason") is None and result.get("other_probability", 0.0) >= 0.5
        )
        if result.get("reason") == "crop_mismatch" and candidates:
            assessment.update(
                outcome="inconclusive",
                reason_codes=["crop_mismatch", "research_model_unvalidated"],
                candidates=candidates,
                next_action="select_supported_crop",
            )
        else:
            assessment.update(
                outcome="unsupported_input" if other else "retake_photo",
                reason_codes=[
                    "other_plant_or_not_leaf" if other else "insufficient_evidence",
                    "research_model_unvalidated",
                ],
                next_action="retake_photo",
            )
    else:
        assessment.update(
            outcome="inconclusive",
            reason_codes=["low_confidence", "research_model_unvalidated"],
            candidates=candidates,
            next_action="consult_expert",
        )
    return assessment


class KzPredictor:
    """Adapt the web classifier to the durable worker assessment contract."""

    def __init__(self, bundle: KzBundle):
        self.bundle = bundle
        self.classifier = Classifier(bundle)

    def predict(self, image_bytes: bytes, crop_id: str, organ: str = "leaf") -> dict:
        if not self.bundle.supports(crop_id, organ):
            return dict(
                _empty_result(),
                outcome="unsupported_input",
                reason_codes=["unsupported_crop_or_organ", "research_model_unvalidated"],
                next_action="select_supported_crop",
            )
        crop = None if crop_id == "auto" else crop_id
        result = self.classifier.predict(image_bytes, crop)
        attention = None
        if result["status"] != "unrecognized" and result["top"]:
            try:
                image = self.classifier.explain(image_bytes, result["top"][0]["label"])["image"]
                attention = "data:image/jpeg;base64," + base64.b64encode(image).decode()
            except Exception:  # noqa: BLE001 - a missing CAM never invalidates a result
                attention = None
        return to_assessment(result, crop_id, attention)
