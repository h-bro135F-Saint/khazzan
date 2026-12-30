"""Runs against the local Supabase (npm run db:start) with sample numbers only."""

import json
import os
import uuid
from datetime import date, timedelta

import psycopg
import pytest
from fastapi.testclient import TestClient

ADMIN_DB = os.environ.get("TEST_ADMIN_DB", "postgresql://postgres:postgres@127.0.0.1:54322/postgres")
assert "127.0.0.1" in ADMIN_DB, "these tests delete data: local database only"

from main import app  # noqa: E402

A, B, STAFF = ("0500000001", "111111"), ("+966 50 000 0002", "222222"), ("966500000009", "999999")
DAMMAM = {"latitude": 26.43, "longitude": 50.10}
RIYADH = {"latitude": 24.71, "longitude": 46.67}


@pytest.fixture
def root():
    with psycopg.connect(ADMIN_DB, autocommit=True) as c:
        yield c


@pytest.fixture(autouse=True)
def clean(root):
    root.execute(
        "truncate khazzan.users, khazzan.consents, khazzan.properties, khazzan.tanks, khazzan.waiting_list, "
        "khazzan.service_requests, khazzan.data_requests, khazzan.audit_log, khazzan_private.otp_attempts cascade"
    )
    root.execute("delete from auth.users")


@pytest.fixture
def api():
    # https, so the browser cookie marked Secure is kept.
    with TestClient(app, base_url="https://testserver") as c:
        yield c


def sign_in(api, who, consent=True):
    phone, code = who
    assert api.post("/api/v1/auth/otp/request", json={"phone": phone}).status_code == 202
    r = api.post("/api/v1/auth/otp/verify", json={"phone": phone, "code": code},
                 headers={"X-Khazzan-Client": "mobile"})
    assert r.status_code == 200, r.text
    h = {"Authorization": "Bearer " + r.json()["access_token"]}
    if consent:
        r = api.post("/api/v1/me/consents", json={"purpose": "service", "version": "draft-1", "given": True}, headers=h)
        assert r.status_code == 200, r.text
    return h


def code(r):
    return r.json()["error"]["code"]


def add_property(api, h, **over):
    return api.post("/api/v1/properties", headers=h, json={
        "name": "Home", "type": "villa", "district": "Al Shati", **DAMMAM, **over})


def add_tank(api, h, pid, **over):
    return api.post("/api/v1/tanks", headers=h, json={
        "property_id": pid, "name": "Roof", "type": "rooftop", "size_band": "small", **over})


# ---------------------------------------------------------------- sign-in

def test_sign_in_creates_an_arabic_customer(api):
    me = api.get("/api/v1/me", headers=sign_in(api, A, consent=False)).json()
    assert me["phone"] == "+966500000001" and me["language"] == "ar" and me["role"] == "customer"
    assert me["consents"] == {}


@pytest.mark.parametrize("phone", ["0112345678", "+14155550100", "050000001", "", "abc"])
def test_only_saudi_mobiles(api, phone):
    r = api.post("/api/v1/auth/otp/request", json={"phone": phone})
    assert r.status_code == 422 and code(r) == "invalid_phone"


def test_arabic_digits_work(api):
    assert api.post("/api/v1/auth/otp/request", json={"phone": "٠٥٠٠٠٠٠٠٠١"}).json()["phone"] == "+966500000001"
    r = api.post("/api/v1/auth/otp/verify", json={"phone": "٠٥٠٠٠٠٠٠٠١", "code": "١١١١١١"})
    assert r.status_code == 200


def test_wrong_code_then_lockout(api):
    api.post("/api/v1/auth/otp/request", json={"phone": A[0]})
    for _ in range(5):
        r = api.post("/api/v1/auth/otp/verify", json={"phone": A[0], "code": "000000"})
        assert r.status_code == 422 and code(r) == "wrong_code"
    # The right code no longer helps until the lock passes.
    r = api.post("/api/v1/auth/otp/verify", json={"phone": A[0], "code": A[1]})
    assert r.status_code == 429 and code(r) == "too_many_attempts"


def test_code_requests_are_limited(api, root):
    # Counted directly: the sign-in service also spaces requests by a few seconds.
    allowed = [root.execute("select khazzan_private.otp_allow('+966500000001','request')").fetchone()[0] for _ in range(6)]
    assert allowed == [True] * 5 + [False]
    assert code(api.post("/api/v1/auth/otp/request", json={"phone": A[0]})) == "too_many_attempts"


def test_browser_gets_cookie_not_token(api):
    api.post("/api/v1/auth/otp/request", json={"phone": A[0]})
    r = api.post("/api/v1/auth/otp/verify", json={"phone": A[0], "code": A[1]})
    assert r.json()["refresh_token"] is None
    cookie = r.headers["set-cookie"].lower()
    assert "httponly" in cookie and "samesite=strict" in cookie
    r = api.post("/api/v1/auth/refresh")
    assert r.status_code == 200
    h = {"Authorization": "Bearer " + r.json()["access_token"]}
    assert api.post("/api/v1/auth/logout", headers=h).status_code == 204
    assert api.post("/api/v1/auth/refresh").status_code == 401


@pytest.mark.parametrize("h", [{}, {"Authorization": "Bearer nonsense"}, {"Authorization": "Basic x"}])
def test_no_access_without_a_valid_session(api, h):
    for path in ("/me", "/properties", "/tanks"):
        r = api.get("/api/v1" + path, headers=h)
        assert r.status_code == 401 and code(r) == "signed_out"


def test_suspended_account_is_blocked(api, root):
    h = sign_in(api, A)
    root.execute("update khazzan.users set status = 'suspended'")
    assert code(api.get("/api/v1/properties", headers=h)) == "account_inactive"


# ---------------------------------------------------------------- consent

def test_consent_is_needed_and_kept_as_history(api, root):
    h = sign_in(api, A, consent=False)
    assert code(add_property(api, h)) == "consent_required"
    for v in ("v1", "v1", "v2"):
        api.post("/api/v1/me/consents", json={"purpose": "service", "version": v, "given": True}, headers=h)
    assert api.get("/api/v1/me", headers=h).json()["consents"] == {"service": "v2"}
    assert root.execute("select count(*) from khazzan.consents").fetchone()[0] == 2
    assert add_property(api, h).status_code == 201
    api.post("/api/v1/me/consents", json={"purpose": "service", "version": "v2", "given": False}, headers=h)
    assert code(add_property(api, h)) == "consent_required"


# ------------------------------------------------------------- properties

def test_property_life(api):
    h = sign_in(api, A)
    p = add_property(api, h, access_notes="Side gate").json()
    assert p["zone"]["name_en"] == "Dammam (sample)" and p["tank_count"] == 0
    r = api.patch(f"/api/v1/properties/{p['id']}", json={"name": "Family home", "access_notes": None}, headers=h)
    assert r.json()["name"] == "Family home" and r.json()["access_notes"] is None
    t = add_tank(api, h, p["id"]).json()
    assert api.get("/api/v1/properties", headers=h).json()["items"][0]["tank_count"] == 1
    assert api.delete(f"/api/v1/properties/{p['id']}", headers=h).status_code == 204
    assert api.get("/api/v1/properties", headers=h).json()["items"] == []
    assert api.get(f"/api/v1/tanks/{t['id']}", headers=h).status_code == 404


def test_archiving_erases_nothing(api, root):
    h = sign_in(api, A)
    p = add_property(api, h).json()
    add_tank(api, h, p["id"])
    api.delete(f"/api/v1/properties/{p['id']}", headers=h)
    assert root.execute("select count(*) from khazzan.tanks where archived_at is not null").fetchone()[0] == 1


def test_outside_area_and_waiting_list(api):
    h = sign_in(api, A)
    r = add_property(api, h, **RIYADH)
    assert r.status_code == 422 and code(r) == "outside_service_area"
    assert api.get("/api/v1/zones/check", params=RIYADH, headers=h).json()["available"] is False
    for city in ("Riyadh", "الرياض"):
        assert api.post("/api/v1/waiting-list", json={**RIYADH, "city": city}, headers=h).status_code == 201
    p = add_property(api, h).json()
    assert code(api.patch(f"/api/v1/properties/{p['id']}", json=RIYADH, headers=h)) == "outside_service_area"


def test_bad_input_names_the_field(api):
    h = sign_in(api, A)
    r = add_property(api, h, name="  ")
    assert r.status_code == 422 and r.json()["error"]["fields"] == ["name"]
    p = add_property(api, h).json()
    for bad in ({}, {"name": None}, {"owner_id": str(uuid.uuid4())}):
        assert api.patch(f"/api/v1/properties/{p['id']}", json=bad, headers=h).status_code == 422


# ------------------------------------------------------------------ tanks

@pytest.mark.parametrize("kind,litres,band", [
    ("rooftop", 2500, "small"), ("rooftop", 2501, "medium"), ("rooftop", 5000, "medium"), ("rooftop", 5001, "large"),
    ("ground", 5000, "small"), ("ground", 15000, "medium"), ("ground", 15001, "large"),
])
def test_band_follows_litres(api, kind, litres, band):
    h = sign_in(api, A)
    pid = add_property(api, h).json()["id"]
    assert add_tank(api, h, pid, type=kind, litres=litres, size_band=None).json()["size_band"] == band


def test_tank_dates_and_reminder(api):
    h = sign_in(api, A)
    pid = add_property(api, h).json()["id"]
    t = add_tank(api, h, pid, last_cleaned_on="2026-08-31").json()
    assert t["tank_number"].startswith("KZ-") and t["material"] == "unknown"
    assert t["last_cleaned_source"] == "customer"
    assert (t["reminder_on"], t["reminder_source"]) == ("2027-02-28", "default")
    url = f"/api/v1/tanks/{t['id']}"
    t = api.put(url + "/reminder", json={"reminder_on": "2027-01-15"}, headers=h).json()
    assert t["reminder_source"] == "customer"
    # A date the customer chose survives a later correction.
    t = api.patch(url, json={"last_cleaned_on": "2026-09-01"}, headers=h).json()
    assert t["reminder_on"] == "2027-01-15"
    t = api.put(url + "/reminder", json={"reminder_on": None}, headers=h).json()
    assert t["reminder_on"] is None and t["reminder_source"] is None


def test_unknown_cleaning_date_has_no_reminder(api):
    h = sign_in(api, A)
    t = add_tank(api, h, add_property(api, h).json()["id"]).json()
    assert t["last_cleaned_on"] is None and t["reminder_on"] is None
    t = api.patch(f"/api/v1/tanks/{t['id']}", json={"last_cleaned_on": "2026-10-01"}, headers=h).json()
    assert t["reminder_on"] == "2027-04-01"


def test_future_cleaning_refused(api):
    h = sign_in(api, A)
    pid = add_property(api, h).json()["id"]
    r = add_tank(api, h, pid, last_cleaned_on=str(date.today() + timedelta(days=2)))
    assert code(r) == "last_cleaned_in_future"


def test_customer_cannot_rewrite_a_verified_cleaning(api, root):
    h = sign_in(api, A)
    t = add_tank(api, h, add_property(api, h).json()["id"]).json()
    root.execute("update khazzan.tanks set last_cleaned_on = '2026-12-01', last_cleaned_source = 'verified_job'")
    url = f"/api/v1/tanks/{t['id']}"
    assert code(api.patch(url, json={"last_cleaned_on": "2026-12-20"}, headers=h)) == "last_cleaned_verified"
    assert api.patch(url, json={"name": "New name"}, headers=h).json()["last_cleaned_source"] == "verified_job"


def test_choosing_a_band_clears_litres(api):
    h = sign_in(api, A)
    t = add_tank(api, h, add_property(api, h).json()["id"], litres=2000).json()
    t = api.patch(f"/api/v1/tanks/{t['id']}", json={"size_band": "large"}, headers=h).json()
    assert t["size_band"] == "large" and t["litres"] is None


# ------------------------------------------------- one customer vs another

def test_customers_cannot_reach_each_other(api):
    a, b = sign_in(api, A), sign_in(api, B)
    p = add_property(api, a).json()["id"]
    t = add_tank(api, a, p).json()["id"]
    assert api.get("/api/v1/properties", headers=b).json()["items"] == []
    assert api.get("/api/v1/tanks", headers=b).json()["items"] == []
    for method, path, body in [
        ("GET", f"/properties/{p}", None), ("PATCH", f"/properties/{p}", {"name": "x"}),
        ("DELETE", f"/properties/{p}", None), ("GET", f"/tanks/{t}", None),
        ("PATCH", f"/tanks/{t}", {"name": "x"}), ("DELETE", f"/tanks/{t}", None),
        ("PUT", f"/tanks/{t}/reminder", {"reminder_on": None}),
    ]:
        assert api.request(method, "/api/v1" + path, json=body, headers=b).status_code == 404, path
    assert add_tank(api, b, p).status_code == 404


# The same rules, tried straight on the database as a signed-in customer,
# because Supabase can also expose tables without going through our API.

def as_customer(uid, statement, aal="aal1"):
    with psycopg.connect(ADMIN_DB) as c:
        c.execute("select set_config('request.jwt.claims', %s, true)",
                  (json.dumps({"sub": str(uid), "role": "authenticated", "aal": aal}),))
        c.execute("set local role authenticated")
        cur = c.execute(statement)
        out = cur.fetchall() if cur.description else cur.rowcount
        c.rollback()
        return out


def test_database_rules_hold_without_the_api(api, root):
    a, b = sign_in(api, A), sign_in(api, B)
    p = add_property(api, a).json()["id"]
    add_tank(api, a, p)
    ua, ub = (api.get("/api/v1/me", headers=h).json()["id"] for h in (a, b))
    for table in ("properties", "tanks"):
        assert as_customer(ub, f"select id from khazzan.{table}") == []
        assert as_customer(ub, f"update khazzan.{table} set name = 'x'") == 0
        assert len(as_customer(ua, f"select id from khazzan.{table}")) == 1
    assert len(as_customer(ub, "select id from khazzan.users")) == 1
    assert as_customer(ua, "select id from khazzan.audit_log") == []
    denied = [
        "update khazzan.users set role = 'admin'",
        "update khazzan.users set phone = '+966500000003'",
        f"update khazzan.properties set owner_id = '{ub}'",
        "update khazzan.tanks set last_cleaned_source = 'verified_job'",
        "delete from khazzan.tanks",
        "delete from khazzan.audit_log",
        "insert into khazzan.audit_log (action, table_name, record_id) values ('x','x','x')",
        "select * from khazzan_private.otp_attempts",
        "select khazzan_private.otp_allow('+966500000001', 'verify')",
        "insert into khazzan.service_zones values (9, 1, 'x', 'x', '((0,0),(1,1),(2,2))', true)",
    ]
    for s in denied:
        with pytest.raises(psycopg.errors.InsufficientPrivilege):
            as_customer(ua, s)
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        as_customer(ub, f"insert into khazzan.tanks (property_id, name, type, size_band) values ('{p}','x','ground','small')")


def test_admin_needs_a_second_factor(api, root):
    add_property(api, sign_in(api, A))
    staff = api.get("/api/v1/me", headers=sign_in(api, STAFF)).json()["id"]
    root.execute("update khazzan.users set role = 'admin' where id = %s", (staff,))
    assert as_customer(staff, "select id from khazzan.properties") == []
    assert len(as_customer(staff, "select id from khazzan.properties", aal="aal2")) == 1
    assert as_customer(staff, "select id from khazzan.audit_log", aal="aal2")


def test_changes_are_logged_with_the_person(api, root):
    h = sign_in(api, A)
    p = add_property(api, h).json()["id"]
    api.patch(f"/api/v1/properties/{p}", json={"name": "Second"}, headers=h)
    uid = api.get("/api/v1/me", headers=h).json()["id"]
    rows = root.execute("select action, actor_id::text, before->>'name', after->>'name' from khazzan.audit_log "
                        "where table_name = 'properties' order by id").fetchall()
    assert rows == [("insert", uid, None, "Home"), ("update", uid, "Home", "Second")]


def test_data_request(api):
    h = sign_in(api, A)
    r = api.post("/api/v1/me/data-requests", json={"type": "export"}, headers=h)
    assert r.status_code == 201 and r.json()["status"] == "open"
    assert code(api.post("/api/v1/me/data-requests", json={"type": "export"}, headers=h)) == "already_exists"
