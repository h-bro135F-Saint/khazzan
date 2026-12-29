"""The online test version: sample numbers only, without Supabase Auth."""

import jwt
import pytest
from khazzan import auth
from khazzan.config import settings
from test_foundation import A, add_property, api, clean, code, root, sign_in  # noqa: F401

SECRET = "x" * 40


@pytest.fixture
def test_version(monkeypatch):
    monkeypatch.setenv("TEST_SIGN_IN", "true")
    monkeypatch.setenv("TEST_SIGN_IN_SECRET", SECRET)

    def no_supabase(*_, **__):
        raise AssertionError("the test version must not call Supabase Auth")
    monkeypatch.setattr(auth, "_auth_call", no_supabase)
    settings.cache_clear()
    yield
    settings.cache_clear()


def test_off_by_default(api):
    assert api.get("/api/v1/auth/options").json() == {"test_numbers": []}
    forged = jwt.encode({"iss": "khazzan-test", "aud": "authenticated", "sub": "x", "use": "access",
                         "exp": 9999999999}, SECRET, algorithm="HS256")
    assert api.get("/api/v1/me", headers={"Authorization": "Bearer " + forged}).status_code == 401


def test_short_secret_is_refused(monkeypatch):
    monkeypatch.setenv("TEST_SIGN_IN", "true")
    monkeypatch.setenv("TEST_SIGN_IN_SECRET", "short")
    settings.cache_clear()
    with pytest.raises(RuntimeError):
        settings()
    settings.cache_clear()


def test_sample_numbers_only(test_version, api):
    assert len(api.get("/api/v1/auth/options").json()["test_numbers"]) == 2
    r = api.post("/api/v1/auth/otp/request", json={"phone": "0551234567"})
    assert r.status_code == 422 and code(r) == "test_number_only"
    r = api.post("/api/v1/auth/otp/verify", json={"phone": "0551234567", "code": "111111"})
    assert r.status_code == 422
    r = api.post("/api/v1/auth/otp/verify", json={"phone": A[0], "code": "222222"})
    assert r.status_code == 422 and code(r) == "wrong_code"


def test_two_accounts_stay_apart(test_version, api):
    a = sign_in(api, A)
    b = sign_in(api, ("0500000002", "222222"))
    pid = add_property(api, a).json()["id"]
    assert api.get(f"/api/v1/properties/{pid}", headers=a).status_code == 200
    assert api.get(f"/api/v1/properties/{pid}", headers=b).status_code == 404
    assert api.get("/api/v1/me", headers=sign_in(api, A)).json()["id"] == api.get("/api/v1/me", headers=a).json()["id"]


def test_browser_session(test_version, api):
    r = api.post("/api/v1/auth/otp/verify", json={"phone": A[0], "code": A[1]})
    assert r.json()["refresh_token"] is None
    cookie = api.cookies["khazzan_refresh"]
    assert api.get("/api/v1/me", headers={"Authorization": "Bearer " + cookie}).status_code == 401
    r = api.post("/api/v1/auth/refresh")
    h = {"Authorization": "Bearer " + r.json()["access_token"]}
    assert api.get("/api/v1/me", headers=h).status_code == 200
    assert api.post("/api/v1/auth/logout", headers=h).status_code == 204
    assert api.post("/api/v1/auth/refresh").status_code == 401


def test_staff_cannot_use_it(test_version, api, root):
    sign_in(api, A)
    root.execute("update khazzan.users set role = 'admin'")
    assert api.post("/api/v1/auth/otp/verify", json={"phone": A[0], "code": A[1]}).status_code == 403
