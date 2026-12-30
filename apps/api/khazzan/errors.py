"""Every error is a code. The apps hold the Arabic and English text."""

import logging

import psycopg
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException

log = logging.getLogger("khazzan")


class ApiError(Exception):
    def __init__(self, status: int, code: str):
        self.status, self.code = status, code


def _body(status: int, code: str, **extra) -> JSONResponse:
    return JSONResponse({"error": {"code": code, **extra}}, status_code=status)


# Raised by the database itself, so the rule holds whoever writes.
_DB_CODES = {
    "KZ001": (422, "outside_service_area"),
    "KZ002": (422, "last_cleaned_in_future"),
    "KZ003": (409, "last_cleaned_verified"),
    "KZ004": (422, "date_not_available"),
    "KZ005": (409, "already_requested"),
    "KZ006": (409, "open_request"),
    "KZ007": (409, "too_many_photos"),
    "KZ008": (429, "too_many_attempts"),
    "KZ009": (403, "account_inactive"),
    "KZ010": (404, "not_found"),
    "42501": (403, "not_allowed"),
    "23505": (409, "already_exists"),
}


def install(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    def api_error(_: Request, e: ApiError):
        return _body(e.status, e.code)

    @app.exception_handler(RequestValidationError)
    def invalid(_: Request, e: RequestValidationError):
        fields = sorted({str(x["loc"][-1]) for x in e.errors()})
        return _body(422, "invalid_input", fields=fields)

    @app.exception_handler(HTTPException)
    def http(_: Request, e: HTTPException):
        return _body(e.status_code, {404: "not_found", 405: "method_not_allowed"}.get(e.status_code, "error"))

    @app.exception_handler(psycopg.Error)
    def database(_: Request, e: psycopg.Error):
        state = e.sqlstate or ""
        if state in _DB_CODES:
            return _body(*_DB_CODES[state])
        if state.startswith("23"):
            return _body(422, "invalid_input", fields=[])
        log.error("database error %s", state or type(e).__name__)
        return _body(503, "try_again")
