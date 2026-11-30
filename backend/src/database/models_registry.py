# backend/src/database/models_registry.py
# ============================================================
# Import all ORM models so SQLAlchemy Base.metadata and Alembic
# discover every table automatically.
# ============================================================

from backend.src.ai_pipeline.model import AgentTrace, AIAssessment  # noqa: F401
from backend.src.applications.model import Application, ApplicationStatusLog  # noqa: F401
from backend.src.auth.model import RefreshToken  # noqa: F401
from backend.src.dispatches.model import Dispatch  # noqa: F401
from backend.src.notifications.model import Notification, UserDevice  # noqa: F401
from backend.src.users.model import User  # noqa: F401
from backend.src.volunteers.model import Volunteer  # noqa: F401
