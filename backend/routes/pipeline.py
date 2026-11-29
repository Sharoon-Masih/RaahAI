# backend/routes/pipeline.py
# ============================================================
# /submit-case — End-to-end pipeline endpoint.
# Accepts raw text, runs all 5 agents, returns full CaseObject.
# This is the primary demo endpoint for the hackathon.
# ============================================================

from __future__ import annotations

import asyncio
import logging
from typing import Optional, Set
from fastapi import APIRouter, HTTPException, status, UploadFile, File, Form, Query
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

from backend.services import firebase_service
from backend.services.pipeline import run_pipeline, run_intake_stage, run_downstream_stages
from shared.schemas import DispatchStatus, SubmissionSource

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/submit", tags=["Pipeline"])

# Strong references to background tasks to prevent garbage collection
_background_tasks: Set[asyncio.Task] = set()

MAX_RAW_INPUT_CHARS = 10000
MAX_SPREADSHEET_SIZE_BYTES = 5 * 1024 * 1024  # 5MB
MAX_SPREADSHEET_ROWS = 100


class SubmitRawRequest(BaseModel):
    raw_input: str
    submission_source: str = "web_form"
    assigned_ngo_id: Optional[str] = None
    sync: Optional[bool] = None


@router.post(
    "/raw",
    summary="Submit raw text input and run pipeline",
    response_model=dict,
    status_code=status.HTTP_200_OK,
)
async def submit_raw(
    req: SubmitRawRequest,
    sync: bool = Query(default=False, description="Run synchronously if True (default False for fast <3s response)"),
) -> dict:
    """
    Submit raw case.
    By default (sync=False):
      1. Runs Stage 1 (Intake Agent)
      2. Persists initial case to Firestore with dispatch_status=PROCESSING
      3. Dispatches Stages 2-5 as an asynchronous background task
      4. Immediately returns case_id and status='processing' (<3s response)

    If sync=True (or req.sync=True):
      Runs all 5 stages synchronously before returning (for tests and spreadsheet batching).
    """
    # Enforce input length limit
    if not req.raw_input or not req.raw_input.strip():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="raw_input cannot be empty.",
        )
    if len(req.raw_input) > MAX_RAW_INPUT_CHARS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"raw_input exceeds maximum allowed length of {MAX_RAW_INPUT_CHARS} characters.",
        )

    is_sync = req.sync if req.sync is not None else sync

    if is_sync:
        # Synchronous execution: await full 5-stage pipeline
        try:
            case = await run_pipeline(
                raw_input=req.raw_input,
                submission_source=req.submission_source,
                assigned_ngo_id=req.assigned_ngo_id,
            )
        except Exception as exc:
            logger.error(f"[Pipeline] Unhandled sync error: {exc}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Pipeline execution failed: {str(exc)}",
            )

        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as exc:
            logger.warning(f"[Pipeline] Firebase write failed after pipeline: {exc}")

        is_success = case.dispatch_status not in (DispatchStatus.FAILED,)
        _status_map = {
            DispatchStatus.DISPATCHED: ("dispatched", "Case successfully processed and dispatched to volunteer."),
            DispatchStatus.PROCESSING: ("processing", "Case is still being processed."),
            DispatchStatus.PENDING_MANUAL: ("received_for_review", "Case received and queued for human review."),
            DispatchStatus.FAILED: ("storage_error", "Case processing failed. Please retry."),
            DispatchStatus.PENDING: ("received", "Case received and queued for processing."),
        }
        status_key, status_msg = _status_map.get(
            case.dispatch_status,
            ("received", "Case received."),
        )

        return {
            "success": is_success,
            "status": status_key,
            "message": status_msg,
            "case_id": case.case_id,
            "ticket_id": case.ticket_id,
            "dispatch_status": case.dispatch_status.value if case.dispatch_status else None,
            "validation_status": case.validation_status.value if case.validation_status else None,
            "severity_score": case.severity_score,
            "severity_level": case.severity_level.value if case.severity_level else None,
            "time_sensitivity": case.time_sensitivity.value if case.time_sensitivity else None,
            "volunteer_assigned": case.volunteer_assigned,
            "sms_draft": case.sms_draft,
            "pipeline_stage": case.pipeline_stage,
            "stage_errors": case.stage_errors,
            "trace_count": len(case.agent_trace),
            "case": case.to_firestore_dict(),
        }

    # Asynchronous fast execution: Intake + persist first (<3s)
    try:
        case, is_dedup = await run_intake_stage(
            raw_input=req.raw_input,
            submission_source=req.submission_source,
            assigned_ngo_id=req.assigned_ngo_id,
        )
    except Exception as exc:
        logger.error(f"[Pipeline] Intake stage failed: {exc}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Intake processing failed: {str(exc)}",
        )

    # If deduplication matched an existing case, return its state immediately
    if is_dedup:
        is_success = case.dispatch_status not in (DispatchStatus.FAILED,)
        status_key = "dispatched" if case.dispatch_status == DispatchStatus.DISPATCHED else "received_for_review"
        return {
            "success": is_success,
            "status": status_key,
            "message": "Duplicate submission detected. Existing case record returned.",
            "case_id": case.case_id,
            "ticket_id": case.ticket_id,
            "dispatch_status": case.dispatch_status.value if case.dispatch_status else None,
            "validation_status": case.validation_status.value if case.validation_status else None,
            "severity_score": case.severity_score,
            "severity_level": case.severity_level.value if case.severity_level else None,
            "time_sensitivity": case.time_sensitivity.value if case.time_sensitivity else None,
            "volunteer_assigned": case.volunteer_assigned,
            "sms_draft": case.sms_draft,
            "pipeline_stage": case.pipeline_stage,
            "stage_errors": case.stage_errors,
            "trace_count": len(case.agent_trace),
            "case": case.to_firestore_dict(),
        }

    # If intake failed or marked manual review, return immediately
    if case.dispatch_status in (DispatchStatus.FAILED, DispatchStatus.PENDING_MANUAL):
        is_success = case.dispatch_status != DispatchStatus.FAILED
        status_key = "received_for_review" if is_success else "storage_error"
        status_msg = "Case queued for manual human review." if is_success else "Failed to parse input."
        return {
            "success": is_success,
            "status": status_key,
            "message": status_msg,
            "case_id": case.case_id,
            "ticket_id": case.ticket_id,
            "dispatch_status": case.dispatch_status.value,
            "validation_status": None,
            "severity_score": None,
            "severity_level": None,
            "time_sensitivity": None,
            "volunteer_assigned": None,
            "sms_draft": None,
            "pipeline_stage": case.pipeline_stage,
            "stage_errors": case.stage_errors,
            "trace_count": len(case.agent_trace),
            "case": case.to_firestore_dict(),
        }

    # Launch background task for Stages 2-5 with strong reference retention
    bg_task = asyncio.create_task(
        run_downstream_stages(
            case=case,
            raw_input=req.raw_input,
            submission_source=req.submission_source,
            assigned_ngo_id=req.assigned_ngo_id,
        )
    )
    _background_tasks.add(bg_task)
    bg_task.add_done_callback(_background_tasks.discard)

    # Immediately return processing response in <3s
    return {
        "success": True,
        "status": "processing",
        "message": "Case received and processing started. Poll GET /cases/{case_id} for progress.",
        "case_id": case.case_id,
        "ticket_id": case.ticket_id,
        "dispatch_status": case.dispatch_status.value if case.dispatch_status else "PROCESSING",
        "validation_status": None,
        "severity_score": None,
        "severity_level": None,
        "time_sensitivity": None,
        "volunteer_assigned": None,
        "sms_draft": None,
        "pipeline_stage": case.pipeline_stage,
        "stage_errors": case.stage_errors,
        "trace_count": len(case.agent_trace),
        "case": case.to_firestore_dict(),
    }


@router.post(
    "/spreadsheet",
    summary="Upload a CSV or XLSX spreadsheet and process row by row with progress streaming",
)
async def submit_spreadsheet(
    file: UploadFile = File(...),
    assigned_ngo_id: Optional[str] = Form(None),
):
    """
    Upload a CSV or XLSX spreadsheet. The system processes each application in the sheet
    row by row using the full 5-agent pipeline.
    
    Returns a StreamingResponse of JSON lines indicating the processing progress
    (e.g., percentage complete), so the mobile app can show a loader.
    """
    import io
    import csv
    import json
    from fastapi.responses import StreamingResponse
    
    content = await file.read()
    if len(content) > MAX_SPREADSHEET_SIZE_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"File size exceeds maximum allowed limit of {MAX_SPREADSHEET_SIZE_BYTES // (1024 * 1024)}MB.",
        )

    filename = file.filename.lower() if file.filename else ""
    
    rows = []
    try:
        if filename.endswith(".csv"):
            text = content.decode("utf-8", errors="ignore")
            reader = csv.DictReader(io.StringIO(text))
            for row in reader:
                # Convert row dictionary to a structured text representation
                row_text = "\\n".join([f"{k}: {v}" for k, v in row.items() if v])
                if row_text.strip():
                    rows.append(row_text)
        elif filename.endswith(".xlsx"):
            import openpyxl
            wb = openpyxl.load_workbook(io.BytesIO(content), data_only=True)
            sheet = wb.active
            headers = [str(cell.value) if cell.value else f"Col_{i}" for i, cell in enumerate(sheet[1])]
            for row in sheet.iter_rows(min_row=2, values_only=True):
                row_dict = dict(zip(headers, row))
                row_text = "\\n".join([f"{k}: {v}" for k, v in row_dict.items() if v])
                if row_text.strip():
                    rows.append(row_text)
        else:
            raise HTTPException(status_code=400, detail="Only .csv and .xlsx files are supported.")
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Failed to parse spreadsheet: {str(exc)}")

    if not rows:
        raise HTTPException(status_code=400, detail="Spreadsheet is empty or invalid.")

    if len(rows) > MAX_SPREADSHEET_ROWS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Spreadsheet exceeds maximum allowed limit of {MAX_SPREADSHEET_ROWS} rows (found {len(rows)}).",
        )

    async def process_spreadsheet_stream():
        total = len(rows)
        for i, row_text in enumerate(rows):
            try:
                case = await run_pipeline(
                    raw_input=row_text,
                    submission_source="spreadsheet",
                    assigned_ngo_id=assigned_ngo_id,
                )
                try:
                    await firebase_service.upsert_case(case.to_firestore_dict())
                except Exception as db_exc:
                    logger.warning(f"[Pipeline] Firebase write failed for row {i+1}: {db_exc}")
                
                percentage = int(((i + 1) / total) * 100)
                is_success = case.dispatch_status not in (DispatchStatus.FAILED, DispatchStatus.PENDING_MANUAL)
                yield json.dumps({
                    "status": "success" if is_success else "manual_review",
                    "row": i + 1,
                    "total": total,
                    "percentage": percentage,
                    "case_id": case.case_id,
                    "dispatch_status": case.dispatch_status.value if case.dispatch_status else None,
                    "validation_status": case.validation_status.value if case.validation_status else None
                }) + "\n"
            except Exception as e:
                percentage = int(((i + 1) / total) * 100)
                yield json.dumps({
                    "status": "error",
                    "row": i + 1,
                    "total": total,
                    "percentage": percentage,
                    "error": str(e)
                }) + "\n"

    return StreamingResponse(process_spreadsheet_stream(), media_type="application/x-ndjson")
