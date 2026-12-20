from datetime import datetime
from typing import Annotated, Any, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, RootModel, model_validator


class DTO(BaseModel):
    model_config = ConfigDict(from_attributes=True, extra="forbid")


class ErrorRead(DTO):
    code: str
    message: str
    details: dict | list | None = None
    request_id: str


class MeRead(DTO):
    id: UUID
    display_name: str | None = None


class RegisterRequest(DTO):
    email: Annotated[str, Field(min_length=3, max_length=254)]
    password: Annotated[str, Field(min_length=8, max_length=128)]
    display_name: Annotated[str | None, Field(max_length=80)] = None


class LoginRequest(DTO):
    email: Annotated[str, Field(min_length=3, max_length=254)]
    password: Annotated[str, Field(min_length=1, max_length=128)]


class TokenRead(DTO):
    access_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    account: MeRead


class ModelRead(DTO):
    version: str
    artifact_sha256: str
    preprocessing_version: str
    decision_policy_version: str


class Candidate(DTO):
    class_id: str
    crop_id: str
    condition_id: str
    score: float | None = Field(ge=0, le=1)
    score_kind: Literal["model_score", "calibrated_probability"]
    score_space: Literal["global_joint", "crop_conditional"]


class Quality(DTO):
    status: Literal["passed", "warning", "unusable", "not_assessed"]
    flags: list[str]


class CropMismatch(DTO):
    crop_id: str
    probability: float = Field(ge=0, le=1)


class AssessmentResult(DTO):
    outcome: Literal["predicted", "inconclusive", "unsupported_input", "retake_photo"]
    reason_codes: list[str]
    prediction: Candidate | None
    candidates: list[Candidate] = Field(max_length=3)
    quality: Quality
    next_action: Literal["view_guidance", "retake_photo", "select_supported_crop", "consult_expert"]
    model_status: Literal["confident", "uncertain", "unrecognized"] | None = None
    crop_mismatch: CropMismatch | None = None
    attention_image: str | None = None

    @model_validator(mode="after")
    def prediction_matches_outcome(self):
        if (self.outcome == "predicted") != (self.prediction is not None):
            raise ValueError("Only predicted outcome has a prediction")
        return self


class ProcessingError(DTO):
    code: str
    message: str
    retryable: bool


class AssessmentBase(DTO):
    id: UUID
    observation_id: UUID
    primary_photo_id: UUID
    crop_id: str
    model: ModelRead
    created_at: datetime
    started_at: datetime | None


class AssessmentPending(AssessmentBase):
    status: Literal["queued", "running"]
    result: None = None
    error: None = None
    finished_at: None = None


class AssessmentCompleted(AssessmentBase):
    status: Literal["completed"]
    result: AssessmentResult
    error: None = None
    finished_at: datetime


class AssessmentFailed(AssessmentBase):
    status: Literal["failed"]
    result: None = None
    error: ProcessingError
    finished_at: datetime


AssessmentVariant = Annotated[
    AssessmentPending | AssessmentCompleted | AssessmentFailed, Field(discriminator="status")
]


class AssessmentRead(RootModel[AssessmentVariant]):
    pass


class AssessmentCreate(DTO):
    observation_id: UUID
    primary_photo_id: UUID


class ObservationCreate(DTO):
    client_observation_id: UUID
    crop_id: str = Field(max_length=64)
    organ: str = Field(max_length=32)
    captured_at: datetime
    field_season_id: UUID | None = None
    notes: str | None = Field(default=None, max_length=1000)

    @model_validator(mode="after")
    def offset_required(self):
        if self.captured_at.tzinfo is None or self.captured_at.utcoffset() is None:
            raise ValueError("captured_at must include timezone offset")
        return self


class PhotoRead(DTO):
    id: UUID
    observation_id: UUID
    purpose: Literal["primary", "context"]
    status: Literal["pending", "ready", "failed"]
    media_type: str
    width: int
    height: int
    sha256: str
    created_at: datetime


class ObservationRead(DTO):
    id: UUID
    client_observation_id: UUID
    crop_id: str
    organ: str
    captured_at: datetime
    field_season_id: None = None
    notes: str | None
    created_at: datetime
    photos: list[PhotoRead]
    assessments: list[AssessmentRead]


class ObservationPage(DTO):
    items: list[ObservationRead]
    next_cursor: str | None


class ClassRead(DTO):
    class_id: str
    condition_id: str


class CropRead(DTO):
    id: str
    name_ru: str
    support_status: Literal["unavailable", "development", "validated"]
    can_assess: bool
    supported_organs: list[str]
    model_version: str | None
    availability_reason: str | None
    classes: list[ClassRead]


class CatalogRead(DTO):
    catalog_version: str
    runtime_mode: Literal["production", "development"]
    crops: list[CropRead]


class ConditionKnowledge(DTO):
    name: str
    healthy: bool = False
    summary: str | None = None
    symptoms: str | None = None
    actions: list[str] = Field(default_factory=list)


class KnowledgeRead(DTO):
    crops: dict[str, str]
    conditions: dict[str, ConditionKnowledge]
    risk_rules: dict[str, dict] = Field(default_factory=dict)


class ModelConditionRead(DTO):
    label: str
    crop: str
    crop_name: str
    condition: str
    condition_name: str
    healthy: bool


class ModelCropRead(DTO):
    id: str
    name: str
    conditions: list[ModelConditionRead]


class ModelInfoRead(DTO):
    name: str
    version: str
    architecture: str
    trained_on: str | None = None
    metrics: dict[str, Any] | None = None
    benchmark: list[dict[str, Any]] | None = None
    thresholds: dict[str, float]
    limitations: list[str] = Field(default_factory=list)
    can_explain: bool
    crops: list[ModelCropRead]


class ContentURL(DTO):
    url: str
    expires_at: datetime


class RiskLocation(DTO):
    lat: float
    lon: float
    precision: float


class RiskFacts(DTO):
    t_mean_48h: float | None = None
    rh_mean_48h: float | None = None
    wet_hours_48h: int = 0
    rain_next_24h_mm: float | None = None
    wind_max_next_24h_ms: float | None = None


class RiskRule(DTO):
    level: Literal["low", "medium", "high"]
    current_level: Literal["low", "medium", "high"] | None = None
    season_pressure: float | None = None
    favorable_days_7d: int | None = None
    days_with_data_7d: int | None = None
    temperature_ok: bool
    humidity_ok: bool
    why: str | None = None
    source: str | None = None
    experimental: bool = True


class RiskHistory(DTO):
    days: int = 0
    rain_7d_mm: float = 0
    rain_14d_mm: float = 0
    wet_days_7d: int = 0
    wet_hours_7d: int = 0
    mean_t_7d: float | None = None


class RiskForecastDay(DTO):
    date: str
    t_mean: float | None = None
    rh_mean: float | None = None
    wet_hours: int = 0
    rain_mm: float = 0
    risks: dict[str, Literal["low", "medium", "high"]] = Field(default_factory=dict)


class RiskRead(DTO):
    source: str
    fetched_at: datetime
    location: RiskLocation
    crop: str | None = None
    facts: RiskFacts
    history: RiskHistory = Field(default_factory=RiskHistory)
    forecast: list[RiskForecastDay] = Field(default_factory=list)
    risks: dict[str, RiskRule] = Field(default_factory=dict)
    spray_ok: bool
    rules_version: int
    experimental: bool


class FeedbackCreate(DTO):
    helpful: bool | None = None
    suspected_error: bool = False
    note: str | None = Field(default=None, max_length=1000)


class FeedbackRead(FeedbackCreate):
    id: UUID
    assessment_id: UUID
    created_at: datetime


class DeleteRead(DTO):
    status: Literal["deletion_pending"] = "deletion_pending"
