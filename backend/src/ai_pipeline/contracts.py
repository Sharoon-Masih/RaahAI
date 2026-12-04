# backend/src/ai_pipeline/contracts.py
# ============================================================
# Internal Pydantic data contracts passed sequentially between
# the 5 stateless AI agents in backend/src/ai_pipeline/agents/.
# ============================================================

from __future__ import annotations

import uuid
from enum import Enum
from typing import List, Optional

from pydantic import BaseModel, Field


class CrisisType(str, Enum):
    FOOD = "food"
    MEDICAL = "medical"
    EDUCATION = "education"
    EMERGENCY_CASH = "emergency_cash"
    FLOOD_RELIEF = "flood_relief"
    SHELTER = "shelter"
    OTHER = "other"


class ValidationStatus(str, Enum):
    VALID = "VALID"
    NEED_MORE_INFO = "NEED_MORE_INFO"
    INVALID = "INVALID"


class SeverityLevel(str, Enum):
    LOW = "LOW"
    MEDIUM = "MEDIUM"
    HIGH = "HIGH"
    CRITICAL = "CRITICAL"


class TimeSensitivity(str, Enum):
    IMMEDIATE = "IMMEDIATE"
    TODAY = "TODAY"
    THIS_WEEK = "THIS_WEEK"


class DispatchStatus(str, Enum):
    PENDING = "PENDING"
    PROCESSING = "PROCESSING"
    DISPATCHED = "DISPATCHED"
    FAILED = "FAILED"
    PENDING_MANUAL = "PENDING_MANUAL"


class LanguageDetected(str, Enum):
    URDU = "urdu"
    ROMAN_URDU = "roman_urdu"
    ENGLISH = "english"
    MIXED = "mixed"
    UNKNOWN = "unknown"


class TraceObject(BaseModel):
    """Agent reasoning trace entry — appended by each agent."""

    agent: str
    timestamp: str
    action: str
    reasoning: str
    tool_calls: List[str] = Field(default_factory=list)
    output_summary: str


class CaseObject(BaseModel):
    """Stateless central payload passed across the 5 sequential AI agents."""

    case_id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    applicant_name: Optional[str] = None
    phone: Optional[str] = None
    location_normalized: Optional[str] = None
    crisis_type: Optional[str] = None
    family_size: int = 1
    income_monthly: int = 0

    has_children: bool = False
    medical_emergency: bool = False
    language_detected: Optional[LanguageDetected] = None
    description_en: str = ""
    description_original: str = ""

    validation_status: Optional[ValidationStatus] = None
    validation_reasons: List[str] = Field(default_factory=list)
    fraud_signals: List[str] = Field(default_factory=list)

    severity_score: Optional[float] = Field(default=None, ge=0.0, le=10.0)
    severity_level: Optional[SeverityLevel] = None
    key_insight: Optional[str] = None
    scoring_breakdown: Optional[dict] = None
    compound_crisis_detected: bool = False
    time_sensitivity: Optional[TimeSensitivity] = None
    delay_consequence: Optional[str] = None
    location_risk_factor: Optional[str] = None

    action_plan: Optional[str] = None
    resource_request: Optional[str] = None
    volunteer_profile_request: Optional[str] = None

    volunteer_assigned: Optional[str] = None
    ticket_id: Optional[str] = None
    sms_draft: Optional[str] = None
    dispatch_status: DispatchStatus = DispatchStatus.PENDING

    pipeline_stage: str = "raw"
    submission_source: Optional[str] = None
    agent_trace: List[TraceObject] = Field(default_factory=list)
    stage_errors: List[str] = Field(default_factory=list)

    def append_trace(self, trace: TraceObject) -> None:
        self.agent_trace.append(trace)
