import logging
from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID, uuid4

import jwt
from fastapi import Depends, FastAPI, File, Form, Header, Query, Request, Response, UploadFile
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse
from starlette.exceptions import HTTPException

from . import schemas as S
from .community import router as community_router
from .consult import router as consult_router
from .config import Settings, get_settings
from .db import make_engine, make_sessions
from .deps import session
from .errors import APIError, error_response
from .identity.auth import Actor, current_actor

ActorDep = Annotated[Actor, Depends(current_actor)]
SessionDep = Annotated[object, Depends(session)]


def create_app(settings: Settings | None = None):
    settings = settings or get_settings()
    app = FastAPI(
        title="AgroVision API",
        version="0.1.0",
        description="Plant observation and durable assessment API. Predictions are hypotheses.",
    )
    app.state.settings = settings
    app.state.engine = make_engine(settings.database_url)
    app.state.sessions = make_sessions(app.state.engine)
    app.state.login_throttle = {}
    app.state.jwks =jwt.PyJWKClient(settings.oidc_jwks_url, timeout=5) if settings.oidc_jwks_url else None

    @app.middleware("http")
    async def trace_and_limit(request: Request, call_next):
        request.state.request_id = str(uuid4())
        # Parser has bounded max file count/part size; bound total HTTP body too, including chunked requests.
        if request.method in {"POST", "PUT", "PATCH"}:
            max_body = (
                settings.max_image_bytes + 128 * 1024 if request.url.path.endswith("/photos") else 64 * 1024
            )
            received = 0
            original_receive = request._receive

            async def bounded_receive():
                nonlocal received
                message = await original_receive()
                received += len(message.get("body", b""))
                if received > max_body:
                    raise APIError(413, "image_too_large", "Превышен допустимый размер запроса.")
                return message

            request._receive = bounded_receive
            length = request.headers.get("content-length")
            if length:
                try:
                    if int(length) > max_body:
                        return error_response(request, 413, "image_too_large", "Превышен размер запроса.")
                except ValueError:
                    return error_response(request, 400, "invalid_request", "Неверная длина запроса.")
        try:
            response = await call_next(request)
        except APIError as exc:
            response = error_response(request, exc.status, exc.code, exc.message, exc.details)
        if response.status_code == 429:
            response.headers["Retry-After"] = "3"
        response.headers["X-Request-ID"] = request.state.request_id
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    @app.exception_handler(APIError)
    async def api_error(request, exc):
        return error_response(request, exc.status, exc.code, exc.message, exc.details)

    @app.exception_handler(RequestValidationError)
    async def validation_error(request, exc):
        # Avoid echoing input (including credentials, notes or arbitrary request content).
        details = [{"loc": list(e["loc"]), "type": e["type"], "msg": e["msg"]} for e in exc.errors()]
        return error_response(request, 422, "invalid_request", "Проверьте поля запроса.", details)

    @app.exception_handler(HTTPException)
    async def http_error(request, exc):
        return error_response(request, exc.status_code, "invalid_request", "Запрос не может быть обработан.")

    @app.exception_handler(Exception)
    async def unexpected_error(request, exc):
        logging.getLogger("agrovision.api").error(
            "request_failed request_id=%s", getattr(request.state, "request_id", "unknown")
        )
        return error_response(
            request, 500, "internal_error", "Временная техническая ошибка. Повторите позже."
        )

    @app.get("/health/live", tags=["health"])
    def live():
        return {"status": "ok"}

    @app.get("/health/ready", tags=["health"])
    def ready(db: SessionDep):
        from sqlalchemy import text

        db.execute(text("SELECT 1"))
        return {
            "status": "ok",
            "runtime_mode": "development"
            if settings.dev_predictor or settings.research_bundle_dir
            else "production",
        }

    errors = {s: {"model": S.ErrorRead} for s in [401, 404, 409, 413, 415, 422, 429, 503]}

    @app.get("/v1/catalog", response_model=S.CatalogRead, tags=["catalog"])
    def catalog():
        from .catalog.service import get_catalog

        return get_catalog(settings)

    @app.get("/v1/knowledge", response_model=S.KnowledgeRead, tags=["catalog"])
    def knowledge():
        from .knowledge import load_knowledge

        return load_knowledge(settings)

    @app.get(
        "/v1/model",
        response_model=S.ModelInfoRead,
        responses={503: {"model": S.ErrorRead}},
        tags=["catalog"],
    )
    def model():
        from .catalog.service import active_kz_bundle
        from .knowledge import load_knowledge

        kz = active_kz_bundle(settings)
        if kz is None:
            raise APIError(503, "model_unavailable", "KZ-модель не настроена на сервере.")
        data = kz.model_info()
        knowledge_data = load_knowledge(settings)
        crops = []
        for crop_id, crop_name in knowledge_data["crops"].items():
            if crop_id not in kz.crops:
                continue
            conditions = []
            for label in kz.classes:
                if not label.startswith(crop_id + "__"):
                    continue
                condition_id = label.split("__", 1)[1]
                info = knowledge_data["conditions"].get(condition_id, {})
                conditions.append(
                    {
                        "label": label,
                        "crop": crop_id,
                        "crop_name": crop_name,
                        "condition": condition_id,
                        "condition_name": info.get("name", condition_id),
                        "healthy": bool(info.get("healthy")),
                    }
                )
            crops.append({"id": crop_id, "name": crop_name, "conditions": conditions})
        data["crops"] = crops
        return data

    @app.get(
        "/v1/risk",
        response_model=S.RiskRead,
        responses={422: {"model": S.ErrorRead}, 503: {"model": S.ErrorRead}},
        tags=["weather"],
    )
    def risk(
        lat: Annotated[float, Query(ge=-90, le=90)],
        lon: Annotated[float, Query(ge=-180, le=180)],
        crop: Annotated[str, Query(min_length=1, max_length=64)],
    ):
        from .catalog.service import active_kz_bundle
        from .knowledge import load_knowledge
        from .weather.client import WeatherUnavailable
        from .weather.rules import validate_rules
        from .weather.service import assess

        kz = active_kz_bundle(settings)
        if kz is None:
            raise APIError(503, "model_unavailable", "Прогноз по погоде доступен вместе с KZ-моделью.")
        if not kz.supports(crop, "leaf"):
            raise APIError(422, "unknown_crop", "Для этой культуры прогноз не поддержан.")
        data = load_knowledge(settings)
        rules = data.get("risk_rules") or {}
        try:
            validate_rules(rules)
        except ValueError as exc:
            raise APIError(503, "risk_rules_unavailable", "Правила погодного риска некорректны.") from exc
        conditions = [label.split("__", 1)[1] for label in kz.classes if label.startswith(crop + "__")]
        try:
            return assess(lat, lon, conditions, rules, crop=crop)
        except WeatherUnavailable as exc:
            raise APIError(503, "weather_unavailable", "Погодный сервис недоступен. Повторите позже.") from exc

    def token_response(account) -> dict:
        from .identity.accounts import issue_token

        if not settings.account_secret:
            raise APIError(503, "auth_unavailable", "Вход по паролю не настроен на сервере.")
        token, ttl = issue_token(settings.account_secret, account)
        return {
            "access_token": token,
            "expires_in": ttl,
            "account": {"id": account.id, "display_name": account.display_name},
        }

    @app.post(
        "/v1/auth/register",
        response_model=S.TokenRead,
        status_code=201,
        responses={409: {"model": S.ErrorRead}, 422: {"model": S.ErrorRead}, 503: {"model": S.ErrorRead}},
        tags=["identity"],
    )
    def register(body: S.RegisterRequest, db: SessionDep):
        from .identity.accounts import register as register_account

        if not settings.account_secret:
            raise APIError(503, "auth_unavailable", "Вход по паролю не настроен на сервере.")
        return token_response(register_account(db, body.email, body.password, body.display_name))

    @app.post(
        "/v1/auth/login",
        response_model=S.TokenRead,
        responses={401: {"model": S.ErrorRead}, 429: {"model": S.ErrorRead}, 503: {"model": S.ErrorRead}},
        tags=["identity"],
    )
    def login(body: S.LoginRequest, request: Request, db: SessionDep):
        from .identity.accounts import authenticate

        if not settings.account_secret:
            raise APIError(503, "auth_unavailable", "Вход по паролю не настроен на сервере.")
        client = request.client.host if request.client else "unknown"
        return token_response(authenticate(db, app.state.login_throttle, body.email, body.password, client))

    @app.get("/v1/me", response_model=S.MeRead, responses=errors, tags=["identity"])
    def me(actor: ActorDep):
        return {"id": actor.id, "display_name": actor.display_name}

    @app.post(
        "/v1/observations",
        response_model=S.ObservationRead,
        status_code=201,
        responses={200: {"model": S.ObservationRead}, **errors},
        tags=["observations"],
    )
    def create_observation(body: S.ObservationCreate, actor: ActorDep, db: SessionDep, response: Response):
        from .observations.service import create, read

        item, replay = create(db, actor.id, body)
        if replay:
            response.status_code = 200
        return read(db, item)

    @app.get("/v1/observations", response_model=S.ObservationPage, responses=errors, tags=["observations"])
    def history(
        actor: ActorDep,
        db: SessionDep,
        cursor: str | None = None,
        limit: int = Query(20, ge=1, le=100),
        crop_id: str | None = None,
        from_: datetime | None = Query(None, alias="from"),
        to: datetime | None = None,
    ):
        from .observations.service import history as get_history

        return get_history(db, actor.id, cursor, limit, crop_id, from_, to)

    @app.get(
        "/v1/observations/{observation_id}",
        response_model=S.ObservationRead,
        responses=errors,
        tags=["observations"],
    )
    def observation(observation_id: UUID, actor: ActorDep, db: SessionDep):
        from .observations.service import owned, read

        return read(db, owned(db, str(observation_id), actor.id))

    @app.delete(
        "/v1/observations/{observation_id}",
        response_model=S.DeleteRead,
        status_code=202,
        responses=errors,
        tags=["observations"],
    )
    def delete_observation(observation_id: UUID, actor: ActorDep, db: SessionDep):
        from .observations.service import delete

        delete(db, str(observation_id), actor.id)
        return {"status": "deletion_pending"}

    @app.post(
        "/v1/observations/{observation_id}/photos",
        response_model=S.PhotoRead,
        status_code=201,
        responses={200: {"model": S.PhotoRead}, **errors},
        tags=["photos"],
    )
    def upload(
        observation_id: UUID,
        actor: ActorDep,
        db: SessionDep,
        response: Response,
        client_photo_id: Annotated[UUID, Form()],
        purpose: Annotated[Literal["primary", "context"], Form()],
        file: Annotated[UploadFile, File()],
    ):
        from .photos.service import upload_photo

        photo, replay = upload_photo(
            db, settings, actor.id, str(observation_id), str(client_photo_id), purpose, file.file
        )
        if replay:
            response.status_code = 200
        return photo

    @app.get(
        "/v1/photos/{photo_id}/content-url", response_model=S.ContentURL, responses=errors, tags=["photos"]
    )
    def content_url(photo_id: UUID, actor: ActorDep, db: SessionDep):
        from .photos.service import get_content_url

        return get_content_url(db, settings, actor.id, str(photo_id))

    @app.get("/v1/photos/{photo_id}/content", responses=errors, tags=["photos"], response_class=FileResponse)
    def content(photo_id: UUID, actor: ActorDep, db: SessionDep, expires: int, signature: str):
        from .photos.service import content_path

        return FileResponse(
            content_path(db, settings, actor.id, str(photo_id), expires, signature),
            media_type="image/jpeg",
            headers={"Cache-Control": "private, no-store"},
        )

    @app.post(
        "/v1/assessments",
        response_model=S.AssessmentRead,
        status_code=202,
        responses={200: {"model": S.AssessmentRead}, **errors},
        tags=["assessments"],
    )
    def create_assessment(
        body: S.AssessmentCreate,
        actor: ActorDep,
        db: SessionDep,
        response: Response,
        idempotency_key: Annotated[UUID, Header(alias="Idempotency-Key")],
    ):
        from .assessments.service import create

        item, replay = create(db, settings, actor.id, str(idempotency_key), body)
        if replay:
            response.status_code = 200
            response.headers["Idempotency-Replayed"] = "true"
        return item

    @app.get(
        "/v1/assessments/{assessment_id}",
        response_model=S.AssessmentRead,
        responses=errors,
        tags=["assessments"],
    )
    def assessment(assessment_id: UUID, actor: ActorDep, db: SessionDep):
        from .assessments.service import owned

        return owned(db, str(assessment_id), actor.id)

    @app.post(
        "/v1/assessments/{assessment_id}/feedback",
        response_model=S.FeedbackRead,
        status_code=201,
        responses=errors,
        tags=["assessments"],
    )
    def feedback(assessment_id: UUID, body: S.FeedbackCreate, actor: ActorDep, db: SessionDep):
        from .assessments.service import feedback as save_feedback

        return save_feedback(db, str(assessment_id), actor.id, body)

    app.include_router(community_router)
    app.include_router(consult_router)
    return app
