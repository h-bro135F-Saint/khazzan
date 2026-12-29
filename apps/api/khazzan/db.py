"""Database access. Each request runs in one transaction as the signed-in
person, so PostgreSQL's row rules decide what they can see and change."""

import json
from collections.abc import Iterator
from contextlib import contextmanager
from functools import lru_cache

import psycopg
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from .config import settings


@lru_cache
def pool() -> ConnectionPool:
    return ConnectionPool(
        settings().database_url,
        min_size=0,
        max_size=5,
        timeout=10,
        max_idle=60,
        check=ConnectionPool.check_connection,
        # prepare_threshold=None: safe with Supabase's transaction pooler.
        kwargs={"row_factory": dict_row, "prepare_threshold": None},
        open=True,
    )


@contextmanager
def as_api() -> Iterator[psycopg.Connection]:
    with pool().connection() as conn:
        yield conn


@contextmanager
def as_user(claims: dict, ip: str | None) -> Iterator[psycopg.Connection]:
    with pool().connection() as conn:
        conn.execute(
            "select set_config('request.jwt.claims', %s, true), set_config('khazzan.ip', %s, true)",
            (json.dumps(claims), ip or ""),
        )
        conn.execute("set local role authenticated")
        yield conn
