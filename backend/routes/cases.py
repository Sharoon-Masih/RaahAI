# backend/routes/cases.py
# ============================================================
# Dedicated /cases route for status polling and retrieval
# Supports GET /api/v1/cases/{case_id}
# Respects assigned_ngo_id filtering and authorization.
# ============================================================

from __future__ import annotations

import logging
from typing import Optional

from fastapi import APIRouter, HTTPException, Header, Query, status

from backend.services import firebase_service
from shared.schemas import DispatchStatus

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/cases", tags=["Cases"])


@router.get(
    "/{case_id}",
    summary="Retrieve case status and details by case_id for polling and detail views",
    response_model=dict,
)
async def get_case_by_id(
    case_id: str,
    x_assigned_ngo_id: Optional[str] = Header(None, alias="X-Assigned-NGO-ID"),
    assigned_ngo_id_header: Optional[str] = Header(None, alias="assigned_ngo_id"),
    assigned_ngo_id_query: Optional[str] = Query(None, alias="assigned_ngo_id"),
) -> dict:
    """
    Returns pipeline_stage, dispatch_status, severity, ticket_id, volunteer,
    and mapped status for polling.
    Respects assigned_ngo_id: if caller specifies an NGO, enforces matching.
    """
    case = await firebase_service.get_case(case_id)
    if not case:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Case '{case_id}' not found.",
        )

    # Check assigned_ngo_id if provided by caller
    caller_ngo_id = x_assigned_ngo_id or assigned_ngo_id_header or assigned_ngo_id_query
    case_ngo_id = case.get("assigned_ngo_id")

    if caller_ngo_id and case_ngo_id and caller_ngo_id != case_ngo_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Case is assigned to a different NGO.",
        )

    dispatch_status_str = case.get("dispatch_status", "PROCESSING")
    try:
        d_status = DispatchStatus(dispatch_status_str)
    except Exception:
        d_status = DispatchStatus.PROCESSING

    # Map to human-friendly status key for frontend
    _status_map = {
        DispatchStatus.DISPATCHED: ("dispatched", "Case successfully dispatched to volunteer."),
        DispatchStatus.PROCESSING: ("processing", "Case is being processed through the pipeline."),
        DispatchStatus.PENDING_MANUAL: ("received_for_review", "Case received and queued for human review."),
        DispatchStatus.FAILED: ("storage_error", "Case processing failed."),
        DispatchStatus.PENDING: ("processing", "Case queued for processing."),
    }
    status_key, status_msg = _status_map.get(d_status, ("processing", "Processing"))

    severity_val = case.get("severity_level") or (
        f"{case.get('severity_score')}/10" if case.get("severity_score") is not None else None
    )

    return {
        "success": d_status != DispatchStatus.FAILED,
        "status": status_key,
        "message": status_msg,
        "case_id": case.get("case_id"),
        "applicant_name": case.get("applicant_name"),
        "pipeline_stage": case.get("pipeline_stage", "unknown"),
        "dispatch_status": dispatch_status_str,
        "severity": severity_val,
        "severity_level": case.get("severity_level"),
        "severity_score": case.get("severity_score"),
        "time_sensitivity": case.get("time_sensitivity"),
        "ticket_id": case.get("ticket_id"),
        "volunteer": case.get("volunteer_assigned"),
        "volunteer_assigned": case.get("volunteer_assigned"),
        "assigned_ngo_id": case_ngo_id,
        "crisis_type": case.get("crisis_type"),
        "location_normalized": case.get("location_normalized"),
        "stage_errors": case.get("stage_errors", []),
        "agent_trace": case.get("agent_trace", []),
        "case": case,
    }
