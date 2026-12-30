"""Reporting a tank problem, open to everyone.

No sign-in, saved property or tank is needed. Someone who is signed in gets the
report in their own list too. The number is not checked, so the team calls first."""

from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Header, Request
from psycopg.types.json import Jsonb
from pydantic import Field, StringConstraints

from . import db
from .auth import _claims, _ip, saudi_mobile
from .routes import Band, Body, Material, Photo, TankType, text

router = APIRouter(tags=["Reports"])

Email = Annotated[str, StringConstraints(strip_whitespace=True, max_length=254, pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")]


class ReportIn(Body):
    # 1. Basic information
    tank_type: TankType
    size_band: Band
    contact_phone: text(30)
    # 2. Personal details
    first_name: text(49)
    last_name: text(50)
    contact_email: Email | None = None
    city: Literal["dammam", "khobar", "dhahran", "other"]
    district: text(120)
    address: text(200)
    # 3. The problem
    material: Material = "unknown"
    requester: Literal["owner", "tenant", "manager"] | None = None
    problem: Literal["leak", "dirty", "smell", "cover", "other"]
    note: text(500)
    # 4. Photos
    photos: Annotated[list[Photo], Field(max_length=3)] = []
    # The privacy note shown above the send button.
    privacy_version: text(40)
    # One of the signed-in customer's own tanks, when the report starts from its page.
    tank_id: UUID | None = None


@router.post("/reports", status_code=201)
def send_report(body: ReportIn, request: Request, authorization: Annotated[str | None, Header()] = None) -> dict:
    user = _claims(authorization)["sub"] if authorization else None
    values = body.model_dump(mode="json", exclude={"photos", "tank_id", "first_name", "last_name"})
    values["contact_name"] = f"{body.first_name} {body.last_name}"
    values["contact_phone"] = saudi_mobile(body.contact_phone)
    with db.as_api() as conn:
        row = conn.execute(
            "select * from khazzan_private.send_report(%s, %s::uuid, %s::uuid, %s, %s::bytea[])",
            (_ip(request) or "unknown", user, body.tank_id, Jsonb(values), body.photos)).fetchone()
    # The id only helps someone who can sign in and open it.
    return {"request_number": row["request_number"], "id": row["id"] if user else None}
