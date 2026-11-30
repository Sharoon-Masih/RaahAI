# backend/src/ai_pipeline/schema.py
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict

from backend.src.ai_pipeline.model import PipelineStatus


class AIAssessmentResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    application_id: uuid.UUID
    pipeline_status: PipelineStatus
    pipeline_stage: str
    validation_status: Optional[str] = None
    validation_reasons: list[str]
    fraud_signals: list[str]
    severity_score: Optional[float] = None
    severity_level: Optional[str] = None
    time_sensitivity: Optional[str] = None
    key_insight: Optional[str] = None
    scoring_breakdown: Optional[dict] = None
    compound_crisis_detected: bool
    delay_consequence: Optional[str] = None
    location_risk_factor: Optional[str] = None
    recommended_action_plan: Optional[str] = None
    recommended_resource: Optional[str] = None
    recommended_volunteer_profile: Optional[str] = None
    recommended_volunteer_id: Optional[uuid.UUID] = None
    suggested_sms_draft: Optional[str] = None
    stage_errors: list[str]
    gemini_calls_count: int
    processed_at: Optional[datetime] = None


class AgentTraceResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    run_number: int
    agent_name: str
    action: str
    reasoning: str
    tool_calls: list[str]
    output_summary: str
    created_at: datetime
