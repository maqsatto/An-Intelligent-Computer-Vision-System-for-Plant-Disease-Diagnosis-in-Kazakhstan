"""Chat with a consultant about one assessment (local LLM via Ollama), saved per assessment."""

import json
import os
from urllib.request import Request as HttpRequest
from urllib.request import urlopen
from uuid import UUID

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field
from sqlalchemy import Integer, String, Text, Uuid, select
from sqlalchemy.orm import Mapped, mapped_column

from .assessments.service import owned
from .db import Base
from .deps import session
from .errors import APIError
from .identity.auth import current_actor
from .knowledge import load_knowledge

MODEL = os.getenv("AGRO_CHAT_MODEL", "qwen3.5:2b")
OLLAMA = "http://127.0.0.1:11434/api/chat"
RULES = (
    "Ты консультант по уходу за растениями. Отвечай по-русски, простыми словами, не длиннее пяти предложений. "
    "Говори только о растениях, этой болезни, уходе и профилактике. Не повторяй свои прошлые ответы. "
    "Диагноз ниже — гипотеза модели по одному фото, не утверждай его как факт. "
    "Само фото ты не видишь. Не называй дозировки и торговые названия пестицидов: "
    "отправляй к агроному. Если в справке нет ответа, честно скажи об этом."
)


class ConsultMessage(Base):
    __tablename__ = "consult_messages"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    assessment_id: Mapped[str] = mapped_column(Uuid(as_uuid=False), index=True)
    role: Mapped[str] = mapped_column(String(16))
    text: Mapped[str] = mapped_column(Text)


class Question(BaseModel):
    text: str = Field(min_length=1, max_length=500)
    attach: UUID | None = None  # another assessment of the same user


CROPS = {
    "wheat": "пшеница", "sunflower": "подсолнечник", "maize": "кукуруза", "potato": "картофель",
    "tomato": "томат", "cucumber": "огурец", "apple": "яблоня", "grape": "виноград",
}


router = APIRouter(prefix="/v1/assessments", tags=["consult"])


def _history(db, assessment_id: str, limit: int):
    query = select(ConsultMessage).where(ConsultMessage.assessment_id == assessment_id)
    rows = db.scalars(query.order_by(ConsultMessage.id.desc()).limit(limit)).all()
    return [{"role": m.role, "text": m.text} for m in reversed(rows)]


@router.get("/{assessment_id}/consult")
def history(assessment_id: UUID, actor=Depends(current_actor), db=Depends(session)):
    owned(db, str(assessment_id), actor.id)
    return {"items": _history(db, str(assessment_id), 100)}


@router.post("/{assessment_id}/consult")
def consult(
    assessment_id: UUID, body: Question, request: Request, actor=Depends(current_actor), db=Depends(session)
):
    key = str(assessment_id)
    best = (owned(db, key, actor.id).result or {}).get("prediction")
    if not best:
        raise APIError(409, "no_diagnosis", "Нет диагноза для консультации.")
    info = load_knowledge(request.app.state.settings)["conditions"].get(best["condition_id"], {})
    context = (
        f"Культура: {best['crop_id']}. Состояние: {best['condition_id']}. "
        f"Оценка модели: {best.get('score')}. Справка: {json.dumps(info, ensure_ascii=False)}"
    )
    question = body.text
    if body.attach:
        other = (owned(db, str(body.attach), actor.id).result or {}).get("prediction")
        if not other:
            raise APIError(409, "no_diagnosis", "В этом анализе нет диагноза.")
        extra = load_knowledge(request.app.state.settings)["conditions"].get(other["condition_id"], {})
        name = extra.get("name") or extra.get("title") or other["condition_id"]
        crop = CROPS.get(other["crop_id"], other["crop_id"])
        question = f"[Прикреплён анализ: {crop}, {name}, оценка {other.get('score', 0):.0%}]\n{body.text}"
        context += f" Прикреплённый анализ, справка: {json.dumps(extra, ensure_ascii=False)}"
    turns = _history(db, key, 6) + [{"role": "user", "text": question}]
    db.close()  # do not hold a database connection while the model is thinking
    messages = [{"role": "system", "content": RULES + "\n" + context}]
    messages += [{"role": t["role"], "content": t["text"]} for t in turns]
    payload = {
        "model": MODEL, "messages": messages, "stream": False, "think": False, "keep_alive": "30m",
        "options": {"temperature": 0.3, "num_predict": 300, "num_ctx": 4096},
    }
    try:
        query = HttpRequest(OLLAMA, json.dumps(payload).encode(), {"Content-Type": "application/json"})
        with urlopen(query, timeout=150) as response:
            reply = json.load(response)["message"]["content"].strip()
    except (OSError, ValueError, KeyError):
        raise APIError(503, "consultant_unavailable", "Консультант сейчас недоступен.") from None
    db.add(ConsultMessage(assessment_id=key, role="user", text=question))
    db.add(ConsultMessage(assessment_id=key, role="assistant", text=reply[:4000]))
    db.commit()
    return {"reply": reply[:4000]}
