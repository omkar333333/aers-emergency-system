import re
from typing import Annotated

from email_validator import EmailNotValidError, validate_email
from pydantic import AfterValidator

from app.core.config import get_settings

_DEMO_LOCAL_EMAIL_RE = re.compile(r"^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.local$")


def validate_app_email(value: str) -> str:
    cleaned = value.strip().lower()
    if get_settings().DEMO_MODE and _DEMO_LOCAL_EMAIL_RE.match(cleaned):
        return cleaned
    try:
        info = validate_email(cleaned, check_deliverability=False, test_environment=True)
        return info.normalized.lower()
    except EmailNotValidError as exc:
        raise ValueError(str(exc)) from exc


AppEmailStr = Annotated[str, AfterValidator(validate_app_email)]
