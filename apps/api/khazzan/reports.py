"""Reporting a tank problem and asking for a cleaning, open to everyone.

No sign-in, saved property or tank is needed. Someone who is signed in gets it
in their own list too. The number is not checked, so the team calls first."""

from datetime import date
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Header, Request
from psycopg.types.json import Jsonb
from pydantic import Field, StringConstraints, model_validator

from . import db
from .auth import _claims, _ip, saudi_mobile
from .routes import Band, Body, Material, Photo, TankType, text

router = APIRouter(tags=["Reports"])

Email = Annotated[str, StringConstraints(strip_whitespace=True, max_length=254, pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")]


class Sender(Body):
    """Who asks, and where."""
    contact_phone: text(30)
    first_name: text(49)
    last_name: text(50)
    contact_email: Email | None = None
    city: Literal["dammam", "khobar", "dhahran", "other"]
    district: text(120)
    address: text(200)
    # The privacy note shown above the send button.
    privacy_version: text(40)


class ReportIn(Sender):
    tank_type: TankType
    size_band: Band
    material: Material = "unknown"
    requester: Literal["owner", "tenant", "manager"] | None = None
    problem: Literal["leak", "dirty", "smell", "cover", "other"]
    note: text(500)
    photos: Annotated[list[Photo], Field(max_length=3)] = []
    # One of the signed-in customer's own tanks, when the report starts from its page.
    tank_id: UUID | None = None


class CleaningIn(Sender):
    # At least one of the two tanks.
    roof_size: Band | None = None
    ground_size: Band | None = None
    disinfection: bool = False
    preferred_on: date
    time_of_day: Literal["morning", "afternoon", "evening"]
    note: text(500) | None = None

    @model_validator(mode="after")
    def _has_tank(self):
        if not (self.roof_size or self.ground_size):
            raise ValueError("choose at least one tank")
        return self


def _send(body: Sender, values: dict, request: Request, authorization: str | None,
          tank: UUID | None = None, photos: list[bytes] | None = None) -> dict:
    user = _claims(authorization)["sub"] if authorization else None
    values["contact_name"] = f"{body.first_name} {body.last_name}"
    values["contact_phone"] = saudi_mobile(body.contact_phone)
    with db.as_api() as conn:
        row = conn.execute(
            "select * from khazzan_private.send_report(%s, %s::uuid, %s::uuid, %s, %s::bytea[])",
            (_ip(request) or "unknown", user, tank, Jsonb(values), photos or [])).fetchone()
    # The id only helps someone who can sign in and open it.
    return {"request_number": row["request_number"], "id": row["id"] if user else None}


NAMES = {"first_name", "last_name"}


@router.post("/reports", status_code=201)
def send_report(body: ReportIn, request: Request, authorization: Annotated[str | None, Header()] = None) -> dict:
    values = body.model_dump(mode="json", exclude={"photos", "tank_id", *NAMES})
    return _send(body, values, request, authorization, body.tank_id, body.photos)


@router.post("/cleanings", status_code=201)
def ask_for_cleaning(body: CleaningIn, request: Request, authorization: Annotated[str | None, Header()] = None) -> dict:
    """A request, not a booking: the team calls to agree the day and the price."""
    values = body.model_dump(mode="json", exclude={"roof_size", "ground_size", *NAMES}) | {
        "kind": "cleaning", "tank_type": "rooftop" if body.roof_size else "ground",
        "size_band": body.roof_size or body.ground_size,
        "ground_size_band": body.ground_size if body.roof_size else None}
    return _send(body, values, request, authorization)
