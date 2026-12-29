"""Sign-in for the online test version: two sample numbers with published codes.

No text message is sent and Supabase Auth is not used. Everyone who opens the
test version shares these two accounts, so they must only hold sample data."""

import hmac
import time

import jwt

from . import db
from .config import settings
from .errors import ApiError

_CODES = {"+966500000001": "111111", "+966500000002": "222222"}
_ISSUER = "khazzan-test"
_LIFETIME = {"access": 60 * 60, "refresh": 60 * 60 * 24 * 30}


def numbers() -> list[dict]:
    if not settings().test_secret:
        return []
    return [{"phone": "0" + p.removeprefix("+966"), "code": c} for p, c in _CODES.items()]


def check_number(phone: str) -> None:
    if phone not in _CODES:
        raise ApiError(422, "test_number_only")


def _token(user_id: str, use: str) -> str:
    now = int(time.time())
    return jwt.encode(
        {"iss": _ISSUER, "aud": "authenticated", "role": "authenticated", "sub": user_id,
         "use": use, "iat": now, "exp": now + _LIFETIME[use]},
        settings().test_secret, algorithm="HS256",
    )


def _tokens(user_id: str) -> dict:
    return {"access_token": _token(user_id, "access"), "refresh_token": _token(user_id, "refresh"),
            "expires_in": _LIFETIME["access"]}


def verify(phone: str, code: str) -> dict:
    check_number(phone)
    if not hmac.compare_digest(_CODES[phone], code):
        raise ApiError(422, "wrong_code")
    with db.as_api() as conn:
        user_id = conn.execute("select khazzan_private.test_user(%s) as id", (phone,)).fetchone()["id"]
    if not user_id:
        raise ApiError(403, "not_allowed")
    return _tokens(str(user_id))


def claims(token: str, use: str) -> dict:
    try:
        data = jwt.decode(token, settings().test_secret, algorithms=["HS256"], audience="authenticated",
                          issuer=_ISSUER, options={"require": ["exp", "sub"]})
    except jwt.PyJWTError:
        raise ApiError(401, "signed_out") from None
    if data.get("use") != use:
        raise ApiError(401, "signed_out")
    return data


def refresh(token: str) -> dict:
    return _tokens(claims(token, "refresh")["sub"])
