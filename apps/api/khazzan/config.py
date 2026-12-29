import os
from dataclasses import dataclass
from functools import lru_cache


@dataclass(frozen=True)
class Settings:
    supabase_url: str
    publishable_key: str
    database_url: str
    cookie_secure: bool
    behind_vercel: bool


@lru_cache
def settings() -> Settings:
    env = os.environ
    return Settings(
        supabase_url=env["SUPABASE_URL"].rstrip("/"),
        publishable_key=env["SUPABASE_PUBLISHABLE_KEY"],
        database_url=env["DATABASE_URL"],
        cookie_secure=env.get("COOKIE_SECURE", "true").lower() != "false",
        behind_vercel=env.get("VERCEL") == "1",
    )
