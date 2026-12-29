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
    # Set only on the test version: sample numbers with published codes sign in.
    test_secret: str | None


@lru_cache
def settings() -> Settings:
    env = os.environ
    test_secret = None
    if env.get("TEST_SIGN_IN", "").lower() == "true":
        test_secret = env["TEST_SIGN_IN_SECRET"]
        if len(test_secret) < 32:
            raise RuntimeError("TEST_SIGN_IN_SECRET needs at least 32 characters")
    return Settings(
        supabase_url=env["SUPABASE_URL"].rstrip("/"),
        publishable_key=env["SUPABASE_PUBLISHABLE_KEY"],
        database_url=env["DATABASE_URL"],
        cookie_secure=env.get("COOKIE_SECURE", "true").lower() != "false",
        behind_vercel=env.get("VERCEL") == "1",
        test_secret=test_secret,
    )
