"""Asking for a cleaning and reporting a problem."""

from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import psycopg
import pytest

from test_foundation import A, B, add_property, add_tank, api, as_customer, clean, code, root, sign_in  # noqa: F401

TODAY = datetime.now(ZoneInfo("Asia/Riyadh")).date()
SOON = str(TODAY + timedelta(days=3))


@pytest.fixture
def home(api):  # noqa: F811
    h = sign_in(api, A)
    p = add_property(api, h).json()["id"]
    return h, p, add_tank(api, h, p).json()["id"], add_tank(api, h, p, name="Yard", type="ground").json()["id"]


def ask(api, h, p, tanks, **over):  # noqa: F811
    return api.post("/api/v1/requests", headers=h, json={
        "kind": "cleaning", "property_id": p, "tank_ids": tanks, "preferred_on": SOON, "time_of_day": "morning", **over})


def report(api, h, p, tank, problem="leak", **over):  # noqa: F811
    return api.post("/api/v1/requests", headers=h, json={
        "kind": "problem", "property_id": p, "tank_ids": [tank], "problem": problem, **over})


def test_ask_for_two_tanks_then_cancel(api, home):  # noqa: F811
    h, p, roof, yard = home
    r = ask(api, h, p, [roof, yard, roof], disinfection=True, note=" Call first ")
    assert r.status_code == 201, r.text
    got = r.json()
    assert (got["status"], got["property_name"], got["note"], got["disinfection"]) == ("new", "Home", "Call first", True)
    assert [t["name"] for t in got["tanks"]] == ["Roof", "Yard"]
    assert got["request_number"].startswith("KR-")
    r = api.post(f"/api/v1/requests/{got['id']}/cancel", headers=h)
    assert r.json()["status"] == "cancelled"
    assert code(api.post(f"/api/v1/requests/{got['id']}/cancel", headers=h)) == "request_closed"
    assert ask(api, h, p, [roof]).status_code == 201


def test_report_a_problem(api, home):  # noqa: F811
    h, p, roof, _ = home
    assert report(api, h, p, roof).json()["problem"] == "leak"
    assert report(api, h, p, roof, "smell").status_code == 201
    assert code(report(api, h, p, roof)) == "already_requested"
    assert code(report(api, h, p, roof, "other")) == "invalid_input"
    assert report(api, h, p, roof, "other", note="The lid is loud").status_code == 201


@pytest.mark.parametrize("days, ok", [(0, False), (1, True), (90, True), (91, False)])
def test_dates(api, home, days, ok):  # noqa: F811
    h, p, roof, _ = home
    r = ask(api, h, p, [roof], preferred_on=str(TODAY + timedelta(days=days)))
    assert r.status_code == 201 if ok else code(r) == "date_not_available"


@pytest.mark.parametrize("over", [
    {"tank_ids": []}, {"preferred_on": None}, {"time_of_day": None}, {"problem": "leak"},
    {"kind": "problem"}, {"kind": "problem", "problem": "leak"}, {"status": "done"},
])
def test_mixed_up_requests_are_refused(api, home, over):  # noqa: F811
    h, p, roof, _ = home
    assert code(ask(api, h, p, [roof], **over)) == "invalid_input"


def test_a_double_tap_makes_one_request(api, home):  # noqa: F811
    h, p, roof, yard = home
    with ThreadPoolExecutor(4) as pool:
        got = [r.status_code for r in pool.map(lambda i: ask(api, h, p, [roof, yard][:: 1 if i % 2 else -1]), range(4))]
    assert sorted(got) == [201, 409, 409, 409]
    assert len(api.get("/api/v1/requests", headers=h).json()["items"]) == 1


def test_open_requests_come_first_and_hold_the_tank(api, home, root):  # noqa: F811
    h, p, roof, yard = home
    first = ask(api, h, p, [roof]).json()["id"]
    second = report(api, h, p, yard).json()["id"]
    root.execute("update khazzan.service_requests set status = 'done' where id = %s", (second,))
    assert [r["id"] for r in api.get("/api/v1/requests", headers=h).json()["items"]] == [first, second]
    for path in (f"/tanks/{roof}", f"/properties/{p}"):
        assert code(api.delete("/api/v1" + path, headers=h)) == "open_request"
    assert api.delete(f"/api/v1/tanks/{yard}", headers=h).status_code == 204
    api.post(f"/api/v1/requests/{first}/cancel", headers=h)
    assert api.delete(f"/api/v1/properties/{p}", headers=h).status_code == 204
    assert len(api.get("/api/v1/requests", headers=h).json()["items"]) == 2


def test_needs_consent_and_own_tanks(api, home):  # noqa: F811
    h, p, roof, _ = home
    p2 = add_property(api, h, name="Second").json()["id"]
    assert ask(api, h, p2, [roof]).status_code == 404
    b = sign_in(api, B)
    pb = add_property(api, b).json()["id"]
    assert ask(api, b, p, [roof]).status_code == 404
    assert ask(api, b, pb, [roof]).status_code == 404
    mine = ask(api, h, p, [roof]).json()["id"]
    assert api.get(f"/api/v1/requests/{mine}", headers=b).status_code == 404
    assert api.post(f"/api/v1/requests/{mine}/cancel", headers=b).status_code == 404
    assert api.get("/api/v1/requests", headers=b).json()["items"] == []
    api.post("/api/v1/me/consents", json={"purpose": "service", "version": "draft-1", "given": False}, headers=h)
    assert code(ask(api, h, p, [roof])) == "consent_required"


def test_database_rules_hold_without_the_api(api, home, root):  # noqa: F811
    h, p, roof, yard = home
    b = sign_in(api, B)
    ua, ub = (api.get("/api/v1/me", headers=x).json()["id"] for x in (h, b))
    mine = ask(api, h, p, [roof]).json()["id"]
    for t in ("service_requests", "service_request_tanks"):
        assert as_customer(ub, f"select 1 from khazzan.{t}") == []
        assert len(as_customer(ua, f"select 1 from khazzan.{t}")) == 1
    assert as_customer(ub, "update khazzan.service_requests set status = 'cancelled'") == 0
    assert as_customer(ua, "update khazzan.service_requests set status = 'cancelled'") == 1
    for uid, s in [
        (ua, "update khazzan.service_requests set status = 'done'"),
        (ua, "update khazzan.service_requests set note = 'x'"),
        (ua, "delete from khazzan.service_requests"),
        (ua, "delete from khazzan.service_request_tanks"),
        (ub, f"insert into khazzan.service_request_tanks (request_id, tank_id) values ('{mine}', '{yard}')"),
        (ub, f"insert into khazzan.service_requests (user_id, property_id, kind, problem) values ('{ub}', '{p}', 'problem', 'leak')"),
        (ub, f"insert into khazzan.service_requests (user_id, property_id, kind, problem) values ('{ua}', '{p}', 'problem', 'leak')"),
    ]:
        with pytest.raises(psycopg.errors.InsufficientPrivilege):
            as_customer(uid, s)
    assert root.execute("select count(*) from khazzan.audit_log where table_name = 'service_requests'").fetchone()[0] == 1
