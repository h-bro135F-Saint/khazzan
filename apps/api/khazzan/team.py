"""The Khazzan team's page: sign-in, customer requests and their status.

Separate from customer sign-in on purpose. The test version publishes its sample
customers' codes, and none of them may open this. The browser holds a random
token in a cookie that scripts cannot read; the database keeps only its hash."""

import hashlib
import hmac
import secrets
from collections.abc import Iterator
from typing import Annotated, Literal
from uuid import UUID

import psycopg
from fastapi import APIRouter, Cookie, Depends, Request, Response
from pydantic import Field

from . import db
from .auth import Caller, _ip
from .config import settings
from .errors import ApiError
from .routes import Body, Limit, Offset, photo_response


def _private(response: Response) -> None:
    response.headers["Cache-Control"] = "no-store"


router = APIRouter(prefix="/team", tags=["Team"], dependencies=[Depends(_private)])
COOKIE = "khazzan_team"
COOKIE_PATH = "/api/v1/team"
HOURS = 12  # As long as a session lasts in the database.


def _sha(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def _scrypt(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=5, dklen=32)


def _hash(password: str) -> str:
    salt = secrets.token_bytes(16)
    return salt.hex() + "$" + _scrypt(password, salt).hex()


def _matches(password: str, stored: str | None) -> bool:
    # An unknown name costs the same time as a wrong password.
    salt, _, want = (stored or "00" * 16 + "$").partition("$")
    return hmac.compare_digest(_scrypt(password, bytes.fromhex(salt)).hex(), want)


class SignIn(Body):
    name: Annotated[str, Field(max_length=40)]
    password: Annotated[str, Field(max_length=200)]


class Accept(Body):
    invite: Annotated[str, Field(max_length=100)]
    password: Annotated[str, Field(min_length=12, max_length=200)]


def _limit(request: Request) -> None:
    with db.as_api() as conn:
        ok = conn.execute("select khazzan_private.team_allow(%s) as ok", (_ip(request) or "unknown",)).fetchone()["ok"]
    if not ok:
        raise ApiError(429, "too_many_attempts")


def _start(conn: psycopg.Connection, account: UUID, response: Response) -> None:
    token = secrets.token_urlsafe(32)
    conn.execute("select khazzan_private.team_start(%s, %s)", (account, _sha(token)))
    response.set_cookie(COOKIE, token, max_age=60 * 60 * HOURS, path=COOKIE_PATH,
                        httponly=True, secure=settings().cookie_secure, samesite="strict")


@router.post("/sign-in", status_code=204)
def sign_in(body: SignIn, request: Request, response: Response) -> None:
    _limit(request)
    with db.as_api() as conn:
        row = conn.execute("select * from khazzan_private.team_account(%s)", (body.name,)).fetchone()
    if not _matches(body.password, row and row["password_hash"]):
        raise ApiError(422, "wrong_password")
    with db.as_api() as conn:
        _start(conn, row["id"], response)


@router.post("/accept", status_code=204)
def accept(body: Accept, request: Request, response: Response) -> None:
    """Sets a password with a one-time link, and signs in."""
    _limit(request)
    hashed = _hash(body.password)
    with db.as_api() as conn:
        id_ = conn.execute("select khazzan_private.team_accept(%s, %s) as id", (_sha(body.invite), hashed)).fetchone()["id"]
        if not id_:
            raise ApiError(422, "invite_expired")
        _start(conn, id_, response)


Token = Annotated[str | None, Cookie(alias=COOKIE)]


@router.post("/sign-out", status_code=204)
def sign_out(response: Response, token: Token = None) -> None:
    if token:
        with db.as_api() as conn:
            conn.execute("select khazzan_private.team_end(%s)", (_sha(token),))
    response.delete_cookie(COOKIE, path=COOKIE_PATH)


def member(request: Request, token: Token = None) -> Iterator[Caller]:
    if not token:
        raise ApiError(401, "signed_out")
    with db.as_api() as conn:
        row = conn.execute("select id from khazzan_private.team_session(%s)", (_sha(token),)).fetchone()
    if not row:
        raise ApiError(401, "signed_out")
    # From here the database's row rules decide, as they do for customers.
    with db.as_user({"sub": str(row["id"]), "role": "authenticated"}, _ip(request)) as conn:
        yield Caller(str(row["id"]), conn)


Member = Annotated[Caller, Depends(member, scope="function")]
Status = Literal["new", "confirmed", "done", "cancelled"]

_LIST = """
  select r.id, r.request_number, r.kind, r.status, r.problem, r.preferred_on, r.time_of_day, r.created_at,
    coalesce(r.contact_name, u.name) as customer_name, coalesce(p.district, r.district) as district,
    -- A request from the website is about one or two tanks that aren't saved.
    greatest(case when r.ground_size_band is null then 1 else 2 end,
      (select count(*) from khazzan.service_request_tanks k where k.request_id = r.id)) as tank_count
  from khazzan.service_requests r
  left join khazzan.users u on u.id = r.user_id
  left join khazzan.properties p on p.id = r.property_id"""
# Waiting longest first, then the nearest visit, then the latest closed.
_VIEWS = {
    "new": " where r.status = 'new' order by r.created_at, r.id",
    "confirmed": " where r.status = 'confirmed' order by r.preferred_on nulls first, r.created_at, r.id",
    "closed": " where r.status in ('done', 'cancelled') order by r.updated_at desc, r.id",
}


@router.get("/requests")
def list_requests(me: Member, view: Literal["new", "confirmed", "closed"] = "new",
                  limit: Limit = 50, offset: Offset = 0) -> dict:
    counts = me.conn.execute(
        """select count(*) filter (where status = 'new') as new,
             count(*) filter (where status = 'confirmed') as confirmed,
             count(*) filter (where status in ('done', 'cancelled')) as closed
           from khazzan.service_requests""").fetchone()
    items = me.conn.execute(_LIST + _VIEWS[view] + " limit %s offset %s", (limit, offset)).fetchall()
    return {"counts": counts, "items": items}


@router.get("/requests/{id}")
def get_request(id: UUID, me: Member) -> dict:
    row = me.conn.execute(
        """select r.id, r.request_number, r.kind, r.status, r.problem, r.preferred_on, r.time_of_day,
             r.disinfection, r.note, r.contact_name, r.contact_phone, r.contact_email, r.city, r.district, r.address,
             r.requester, r.tank_type, r.size_band, r.ground_size_band, r.material, r.created_at, r.updated_at,
             array(select f.id from khazzan.request_photos f where f.request_id = r.id order by f.position) as photos,
             case when u.id is not null then jsonb_build_object('name', u.name, 'phone', u.phone, 'language', u.language) end as customer,
             case when p.id is not null then jsonb_build_object('name', p.name, 'type', p.type, 'district', p.district, 'latitude', p.latitude,
               'longitude', p.longitude, 'access_notes', p.access_notes) end as property,
             coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'tank_number', t.tank_number, 'name', t.name,
                'type', t.type, 'size_band', t.size_band, 'litres', t.litres, 'material', t.material,
                'location_note', t.location_note, 'last_cleaned_on', t.last_cleaned_on) order by t.created_at, t.id)
              from khazzan.service_request_tanks k join khazzan.tanks t on t.id = k.tank_id
              where k.request_id = r.id), '[]') as tanks
           from khazzan.service_requests r
           left join khazzan.users u on u.id = r.user_id
           left join khazzan.properties p on p.id = r.property_id
           where r.id = %s""", (id,)).fetchone()
    if not row:
        raise ApiError(404, "not_found")
    return row


@router.get("/requests/{id}/photos/{photo}", response_class=Response)
def get_photo(id: UUID, photo: UUID, me: Member) -> Response:
    return photo_response(me, id, photo)


class Move(Body):
    # What the person saw. If the customer or a colleague was faster, nothing changes.
    seen: Status
    to: Status


@router.post("/requests/{id}/status")
def move_request(id: UUID, body: Move, me: Member) -> dict:
    if get_request(id, me)["status"] != body.seen:
        raise ApiError(409, "request_changed")
    if body.seen not in ("new", "confirmed"):
        raise ApiError(409, "request_closed")
    if body.to != body.seen and not me.conn.execute(
        "update khazzan.service_requests set status = %s where id = %s and status = %s", (body.to, id, body.seen)
    ).rowcount:
        raise ApiError(409, "request_changed")
    return get_request(id, me)
