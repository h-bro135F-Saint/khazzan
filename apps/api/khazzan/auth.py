"""Sign-in with a Saudi mobile number and a one-time code.

Supabase Auth sends and checks the codes. The apps talk only to this API, so
the sign-in service can be replaced without changing them."""

import ipaddress
import re
from collections.abc import Iterator
from dataclasses import dataclass
from functools import lru_cache
from typing import Annotated

import httpx
import jwt
import psycopg
from fastapi import APIRouter, Cookie, Depends, Header, Request, Response
from pydantic import BaseModel, Field

from . import db, test_sign_in
from .config import settings
from .errors import ApiError

router = APIRouter(prefix="/auth", tags=["Sign-in"])
COOKIE = "khazzan_refresh"
COOKIE_PATH = "/api/v1/auth"
_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")


def saudi_mobile(raw: str) -> str:
    """Accepts 05…, 5…, 9665…, 009665… and +9665…, with Arabic digits or spaces."""
    n = re.sub(r"[\s()\-\u200e\u200f\u202a-\u202e]", "", raw.translate(_DIGITS))
    m = re.fullmatch(r"(?:\+?966|00966|0)?(5[0-9]{8})", n)
    if not m:
        raise ApiError(422, "invalid_phone")
    return "+966" + m[1]


class OtpRequest(BaseModel):
    phone: str = Field(max_length=30)


class OtpVerify(OtpRequest):
    code: str = Field(max_length=12)


class RefreshBody(BaseModel):
    refresh_token: str | None = Field(default=None, max_length=500)


class Session(BaseModel):
    access_token: str
    expires_in: int
    # Phone apps only. Browsers get a cookie that scripts cannot read.
    refresh_token: str | None = None


@lru_cache
def _http() -> httpx.Client:
    s = settings()
    return httpx.Client(
        base_url=s.supabase_url + "/auth/v1", headers={"apikey": s.publishable_key}, timeout=10
    )


def _auth_call(path: str, body: dict | None = None, headers: dict | None = None) -> httpx.Response:
    try:
        r = _http().post(path, json=body or {}, headers=headers)
    except httpx.HTTPError:
        raise ApiError(503, "try_again") from None
    if r.status_code == 429:
        raise ApiError(429, "too_many_attempts")
    if r.status_code >= 500:
        raise ApiError(503, "try_again")
    return r


def _limit(phone: str, kind: str) -> None:
    with db.as_api() as conn:
        ok = conn.execute("select khazzan_private.otp_allow(%s, %s) as ok", (phone, kind)).fetchone()["ok"]
    if not ok:
        raise ApiError(429, "too_many_attempts")


def _session(data: dict, response: Response, mobile: bool) -> Session:
    if not mobile:
        response.set_cookie(
            COOKIE, data["refresh_token"], max_age=60 * 60 * 24 * 30, path=COOKIE_PATH,
            httponly=True, secure=settings().cookie_secure, samesite="strict",
        )
    response.headers["Cache-Control"] = "no-store"
    return Session(
        access_token=data["access_token"], expires_in=data["expires_in"],
        refresh_token=data["refresh_token"] if mobile else None,
    )


Client = Annotated[str | None, Header(alias="X-Khazzan-Client")]


@router.get("/options")
def options() -> dict:
    """The sample numbers people can sign in with. Empty outside the test version."""
    return {"test_numbers": test_sign_in.numbers()}


@router.post("/otp/request", status_code=202)
def request_otp(body: OtpRequest) -> dict:
    phone = saudi_mobile(body.phone)
    if settings().test_secret:
        test_sign_in.check_number(phone)
        return {"phone": phone}
    _limit(phone, "request")
    if _auth_call("/otp", {"phone": phone, "create_user": True}).status_code >= 400:
        raise ApiError(502, "code_not_sent")
    return {"phone": phone}


@router.post("/otp/verify")
def verify_otp(body: OtpVerify, response: Response, client: Client = None) -> Session:
    phone = saudi_mobile(body.phone)
    code = body.code.translate(_DIGITS).strip()
    if not re.fullmatch(r"[0-9]{6}", code):
        raise ApiError(422, "wrong_code")
    if settings().test_secret:
        return _session(test_sign_in.verify(phone, code), response, client == "mobile")
    _limit(phone, "verify")
    r = _auth_call("/verify", {"type": "sms", "phone": phone, "token": code})
    if r.status_code >= 400:
        raise ApiError(422, "wrong_code")
    return _session(r.json(), response, client == "mobile")


@router.post("/refresh")
def refresh(
    response: Response, body: RefreshBody | None = None, client: Client = None,
    cookie: Annotated[str | None, Cookie(alias=COOKIE)] = None,
) -> Session:
    mobile = client == "mobile"
    token = (body.refresh_token if body else None) if mobile else cookie
    if not token:
        raise ApiError(401, "signed_out")
    if settings().test_secret:
        return _session(test_sign_in.refresh(token), response, mobile)
    r = _auth_call("/token?grant_type=refresh_token", {"refresh_token": token})
    if r.status_code >= 400:
        raise ApiError(401, "signed_out")
    return _session(r.json(), response, mobile)


@router.post("/logout", status_code=204)
def logout(response: Response, authorization: Annotated[str | None, Header()] = None) -> None:
    if authorization and not settings().test_secret:
        _auth_call("/logout?scope=local", headers={"Authorization": authorization})
    response.delete_cookie(COOKIE, path=COOKIE_PATH)


@lru_cache
def _keys() -> jwt.PyJWKClient:
    return jwt.PyJWKClient(settings().supabase_url + "/auth/v1/.well-known/jwks.json", lifespan=600)


@dataclass
class Caller:
    id: str
    conn: psycopg.Connection


def _claims(authorization: str | None) -> dict:
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise ApiError(401, "signed_out")
    if settings().test_secret:
        return test_sign_in.claims(token, "access")
    try:
        key = _keys().get_signing_key_from_jwt(token)
        return jwt.decode(
            token, key.key, algorithms=["ES256", "RS256"], audience="authenticated",
            issuer=settings().supabase_url + "/auth/v1", options={"require": ["exp", "sub"]},
        )
    except jwt.PyJWKClientConnectionError:
        raise ApiError(503, "try_again") from None
    except jwt.PyJWTError:
        raise ApiError(401, "signed_out") from None


def _ip(request: Request) -> str | None:
    # Vercel sets x-real-ip itself. Elsewhere, trust only the socket.
    raw = request.headers.get("x-real-ip") if settings().behind_vercel else (
        request.client.host if request.client else None
    )
    try:
        return str(ipaddress.ip_address(raw or ""))
    except ValueError:
        return None


def caller(request: Request, authorization: Annotated[str | None, Header()] = None) -> Iterator[Caller]:
    claims = _claims(authorization)
    with db.as_user(claims, _ip(request)) as conn:
        me = conn.execute("select status from khazzan.users where id = auth.uid()").fetchone()
        if not me:
            raise ApiError(401, "signed_out")
        if me["status"] != "active":
            raise ApiError(403, "account_inactive")
        yield Caller(claims["sub"], conn)


Me = Annotated[Caller, Depends(caller, scope="function")]
