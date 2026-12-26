"""Town and region chats with optional public profiles and shared photos."""

from datetime import UTC, datetime
from io import BytesIO
from typing import Annotated
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, File, Form, Request, UploadFile
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlalchemy import DateTime, Float, String, Uuid, select
from sqlalchemy.orm import Mapped, mapped_column

from .db import Base
from .deps import session
from .errors import APIError
from .identity.auth import current_actor
from .models import Assessment, Observation, Photo
from .photos.storage import LocalImageStore

COMMUNITIES = {"astana": "Астана", "akmola": "Ақмола"}


class CommunityMessage(Base):
    __tablename__ = "community_messages"
    id: Mapped[str] = mapped_column(Uuid(as_uuid=False), primary_key=True, default=lambda: str(uuid4()))
    community_id: Mapped[str] = mapped_column(String(32), index=True)
    author_id: Mapped[str] = mapped_column(Uuid(as_uuid=False))
    author_name: Mapped[str] = mapped_column(String(80))
    text: Mapped[str] = mapped_column(String(1000))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(UTC))
    photo_key: Mapped[str | None] = mapped_column(String(64))
    crop_id: Mapped[str | None] = mapped_column(String(64))
    condition_id: Mapped[str | None] = mapped_column(String(64))
    probability: Mapped[float | None] = mapped_column(Float)
    source: Mapped[str | None] = mapped_column(String(16))
    reply_to: Mapped[str | None] = mapped_column(Uuid(as_uuid=False))


class CommunityProfile(Base):
    __tablename__ = "community_profiles"
    user_id: Mapped[str] = mapped_column(Uuid(as_uuid=False), primary_key=True)
    name: Mapped[str] = mapped_column(String(80), default="")
    city: Mapped[str] = mapped_column(String(80), default="")
    crops: Mapped[str] = mapped_column(String(200), default="")
    about: Mapped[str] = mapped_column(String(500), default="")


class MessageCreate(BaseModel):
    text: str = Field(min_length=1, max_length=1000)
    reply_to: UUID | None = None


class ShareCreate(BaseModel):
    observation_id: UUID
    text: str = Field(default="", max_length=1000)
    reply_to: UUID | None = None


class ProfileWrite(BaseModel):
    name: str = Field(default="", max_length=80)
    city: str = Field(default="", max_length=80)
    crops: str = Field(default="", max_length=200)
    about: str = Field(default="", max_length=500)


router = APIRouter(prefix="/v1/communities", tags=["communities"])


def _check(community_id: str):
    if community_id not in COMMUNITIES:
        raise APIError(404, "not_found", "Сообщество не найдено.")


def _store(request: Request):
    # A subfolder: the observation cleanup removes unknown files in the storage root.
    return LocalImageStore(request.app.state.settings.storage_dir / "community")


def _profile_view(profile, fallback=""):
    fields = ("name", "city", "crops", "about")
    data = {k: (getattr(profile, k) if profile else "") for k in fields}
    data["name"] = data["name"] or fallback or ""
    return data


def _view(m, actor, profile=None, quoted=None, profiles=None):
    created = m.created_at if m.created_at.tzinfo else m.created_at.replace(tzinfo=UTC)
    return {
        "id": str(m.id),
        "author_id": str(m.author_id),
        "author": (profile.name if profile else "") or m.author_name,
        "text": m.text,
        "mine": str(m.author_id) == str(actor.id),
        "created_at": created.isoformat(),
        "has_photo": m.photo_key is not None,
        "crop_id": m.crop_id,
        "condition_id": m.condition_id,
        "probability": m.probability,
        "source": m.source,
        "reply": _quote(m, quoted, profiles or {}),
    }


def _quote(m, quoted, profiles):
    if m.reply_to is None:
        return None
    if quoted is None:
        return {"author": "", "text": "Сообщение удалено"}
    profile = profiles.get(str(quoted.author_id))
    return {
        "author": (profile.name if profile else "") or quoted.author_name,
        "text": quoted.text[:120] or "Фото",
    }


def _add(db, actor, community_id, text, reply_to=None, **extra):
    if reply_to is not None:
        # Only messages of the same chat can be quoted.
        _message(db, community_id, reply_to)
        extra["reply_to"] = str(reply_to)
    profile = db.get(CommunityProfile, actor.id)
    name = (profile.name if profile else "") or actor.display_name or "Участник"
    message = CommunityMessage(
        community_id=community_id, author_id=actor.id, author_name=name[:80], text=text, **extra
    )
    db.add(message)
    db.commit()
    return _view(message, actor, profile)


def _save_photo(request, content: bytes) -> str:
    from PIL import Image

    from .photos.service import normalize_image, upload_slots

    settings = request.app.state.settings
    if len(content) > settings.max_image_bytes:
        raise APIError(413, "image_too_large", "Файл должен быть не больше 10 MiB.")
    if not upload_slots.acquire(blocking=False):
        raise APIError(429, "rate_limited", "Сервер занят другими фото. Повторите позже.")
    try:
        # Re-encoding also drops EXIF, including the GPS position of the field.
        normalized, _, _ = normalize_image(content, settings.max_image_pixels)
        with Image.open(BytesIO(normalized)) as image:
            image.thumbnail((1600, 1600))
            output = BytesIO()
            image.save(output, format="JPEG", quality=88)
    finally:
        upload_slots.release()
    key = f"{uuid4()}.jpg"
    _store(request).put(key, output.getvalue())
    return key


def _add_with_photo(request, db, actor, community_id, text, content, **extra):
    key = _save_photo(request, content)
    try:
        return _add(db, actor, community_id, text, photo_key=key, **extra)
    except Exception:
        _store(request).delete(key)
        raise


@router.get("/profile")
def my_profile(actor=Depends(current_actor), db=Depends(session)):
    return _profile_view(db.get(CommunityProfile, actor.id), actor.display_name)


@router.post("/profile")
def save_profile(body: ProfileWrite, actor=Depends(current_actor), db=Depends(session)):
    profile = db.get(CommunityProfile, actor.id) or CommunityProfile(user_id=actor.id)
    for key, value in body.model_dump().items():
        setattr(profile, key, value.strip())
    db.add(profile)
    db.commit()
    return _profile_view(profile, actor.display_name)


@router.get("/profiles/{user_id}")
def public_profile(user_id: UUID, actor=Depends(current_actor), db=Depends(session)):
    return _profile_view(db.get(CommunityProfile, str(user_id)))


@router.get("/{community_id}/messages")
def messages(community_id: str, actor=Depends(current_actor), db=Depends(session)):
    _check(community_id)
    query = select(CommunityMessage).where(CommunityMessage.community_id == community_id)
    rows = db.scalars(query.order_by(CommunityMessage.created_at.desc()).limit(100)).all()
    reply_ids = {m.reply_to for m in rows if m.reply_to}
    found_replies = db.scalars(select(CommunityMessage).where(CommunityMessage.id.in_(reply_ids)))
    quoted = {str(m.id): m for m in found_replies}
    authors = {m.author_id for m in [*rows, *quoted.values()]}
    found = db.scalars(select(CommunityProfile).where(CommunityProfile.user_id.in_(authors)))
    profiles = {str(p.user_id): p for p in found}
    items = [
        _view(m, actor, profiles.get(str(m.author_id)), quoted.get(str(m.reply_to)), profiles)
        for m in reversed(rows)
    ]
    return {"items": items}


@router.post("/{community_id}/messages", status_code=201)
def send(community_id: str, body: MessageCreate, actor=Depends(current_actor), db=Depends(session)):
    _check(community_id)
    text = body.text.strip()
    if not text:
        raise APIError(422, "empty_message", "Пустое сообщение.")
    return _add(db, actor, community_id, text, reply_to=body.reply_to)


@router.post("/{community_id}/photos", status_code=201)
def send_photo(
    community_id: str,
    request: Request,
    file: Annotated[UploadFile, File()],
    text: Annotated[str, Form(max_length=1000)] = "",
    crop_id: Annotated[str | None, Form(max_length=64)] = None,
    condition_id: Annotated[str | None, Form(max_length=64)] = None,
    probability: Annotated[float | None, Form(ge=0, le=1)] = None,
    reply_to: Annotated[UUID | None, Form()] = None,
    actor=Depends(current_actor),
    db=Depends(session),
):
    """A new photo, or an on-device history entry whose result is reported by the phone."""
    _check(community_id)
    content = file.file.read(request.app.state.settings.max_image_bytes + 1)
    return _add_with_photo(
        request, db, actor, community_id, text.strip(), content,
        crop_id=crop_id, condition_id=condition_id, probability=probability,
        source="phone" if condition_id else None,
        reply_to=reply_to,
    )


@router.post("/{community_id}/shares", status_code=201)
def share(
    community_id: str,
    body: ShareCreate,
    request: Request,
    actor=Depends(current_actor),
    db=Depends(session),
):
    """Copy one of the sender's own server observations into the chat."""
    _check(community_id)
    observation = db.scalar(
        select(Observation).where(
            Observation.id == str(body.observation_id),
            Observation.owner_id == actor.id,
            Observation.deleted_at.is_(None),
        )
    )
    photo = observation and db.scalar(
        select(Photo)
        .where(Photo.observation_id == observation.id, Photo.status == "ready")
        .order_by(Photo.created_at)
        .limit(1)
    )
    if photo is None:
        raise APIError(404, "not_found", "Фото этого наблюдения не найдено.")
    path = LocalImageStore(request.app.state.settings.storage_dir).path(photo.object_key)
    if not path.is_file():
        raise APIError(503, "storage_unavailable", "Фотография временно недоступна.")
    assessment = db.scalar(
        select(Assessment)
        .where(Assessment.observation_id == observation.id, Assessment.status == "completed")
        .order_by(Assessment.created_at.desc())
        .limit(1)
    )
    result = (assessment.result if assessment else None) or {}
    candidate = (result.get("candidates") or [result.get("prediction")])[0] or {}
    return _add_with_photo(
        request, db, actor, community_id, body.text.strip(), path.read_bytes(),
        crop_id=candidate.get("crop_id") or observation.crop_id,
        condition_id=candidate.get("condition_id"),
        probability=candidate.get("score"),
        source="server" if candidate.get("condition_id") else None,
        reply_to=body.reply_to,
    )


def _message(db, community_id, message_id):
    _check(community_id)
    message = db.get(CommunityMessage, str(message_id))
    if message is None or message.community_id != community_id:
        raise APIError(404, "not_found", "Сообщение не найдено.")
    return message


@router.get("/{community_id}/messages/{message_id}/photo")
def photo(
    community_id: str,
    message_id: UUID,
    request: Request,
    actor=Depends(current_actor),
    db=Depends(session),
):
    message = _message(db, community_id, message_id)
    path = _store(request).path(message.photo_key) if message.photo_key else None
    if path is None or not path.is_file():
        raise APIError(404, "not_found", "Фото не найдено.")
    return FileResponse(path, media_type="image/jpeg")


@router.delete("/{community_id}/messages/{message_id}")
def remove(
    community_id: str,
    message_id: UUID,
    request: Request,
    actor=Depends(current_actor),
    db=Depends(session),
):
    message = _message(db, community_id, message_id)
    if str(message.author_id) != str(actor.id):
        raise APIError(404, "not_found", "Сообщение не найдено.")
    key = message.photo_key
    db.delete(message)
    db.commit()
    if key:
        _store(request).delete(key)
    return {"status": "deleted"}
