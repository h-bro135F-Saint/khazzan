"""The team's page: who gets in, what they see and what they can change."""

import psycopg
import pytest
from fastapi.testclient import TestClient

from main import app
from test_foundation import A, B, add_property, add_tank, api, as_customer, clean, code, root, sign_in  # noqa: F401
from test_requests import ask, home, report  # noqa: F401

PASSWORD = "a long enough password"


@pytest.fixture(autouse=True)
def no_team(root):  # noqa: F811
    root.execute("truncate khazzan_private.team_accounts, khazzan_private.team_sessions, khazzan_private.team_attempts")


def invite(root, name="Hima"):  # noqa: F811
    return root.execute("select khazzan_private.team_invite(%s)", (name,)).fetchone()[0]


def browser():
    return TestClient(app, base_url="https://testserver")


@pytest.fixture
def team(root):  # noqa: F811
    c = browser()
    r = c.post("/api/v1/team/accept", json={"invite": invite(root), "password": PASSWORD})
    assert r.status_code == 204, r.text
    return c


def move(c, id_, seen, to):
    return c.post(f"/api/v1/team/requests/{id_}/status", json={"seen": seen, "to": to})


def test_link_works_once_then_the_password(root, api):  # noqa: F811
    link = invite(root)
    assert api.post("/api/v1/team/accept", json={"invite": link, "password": "short"}).status_code == 422
    r = api.post("/api/v1/team/accept", json={"invite": link, "password": PASSWORD})
    cookie = r.headers["set-cookie"].lower()
    assert all(x in cookie for x in ("httponly", "secure", "samesite=strict", "path=/api/v1/team"))
    assert code(api.post("/api/v1/team/accept", json={"invite": link, "password": PASSWORD})) == "invite_expired"
    c = browser()
    for name, password in (("hima", "wrong"), ("nobody", PASSWORD), ("", "")):
        assert code(c.post("/api/v1/team/sign-in", json={"name": name, "password": password})) == "wrong_password"
    assert c.get("/api/v1/team/requests").status_code == 401
    assert c.post("/api/v1/team/sign-in", json={"name": " HIMA ", "password": PASSWORD}).status_code == 204
    r = c.get("/api/v1/team/requests")
    assert r.status_code == 200 and r.headers["cache-control"] == "no-store"


def test_old_link_and_new_link(root, team):  # noqa: F811
    link = invite(root)
    assert team.get("/api/v1/team/requests").status_code == 200
    root.execute("update khazzan_private.team_accounts set invite_expires_at = now() - interval '1 second'")
    assert code(browser().post("/api/v1/team/accept", json={"invite": link, "password": PASSWORD})) == "invite_expired"
    assert browser().post("/api/v1/team/accept", json={"invite": invite(root), "password": PASSWORD + "2"}).status_code == 204
    assert team.get("/api/v1/team/requests").status_code == 401
    assert code(team.post("/api/v1/team/sign-in", json={"name": "hima", "password": PASSWORD})) == "wrong_password"


def test_session_ends(root, team):  # noqa: F811
    token = team.cookies["khazzan_team"]
    team.post("/api/v1/team/sign-out")
    assert browser().get("/api/v1/team/requests", cookies={"khazzan_team": token}).status_code == 401
    team.post("/api/v1/team/sign-in", json={"name": "hima", "password": PASSWORD})
    root.execute("update khazzan_private.team_sessions set expires_at = now()")
    assert team.get("/api/v1/team/requests").status_code == 401
    team.post("/api/v1/team/sign-in", json={"name": "hima", "password": PASSWORD})
    root.execute("update khazzan_private.team_accounts set active = false")
    assert team.get("/api/v1/team/requests").status_code == 401
    assert code(team.post("/api/v1/team/sign-in", json={"name": "hima", "password": PASSWORD})) == "wrong_password"


def test_guesses_are_limited(api):  # noqa: F811
    got = [code(api.post("/api/v1/team/sign-in", json={"name": "hima", "password": "x"})) for _ in range(11)]
    assert got == ["wrong_password"] * 10 + ["too_many_attempts"]


def test_customers_cannot_get_in(api, home, team, root):  # noqa: F811
    h, p, roof, _ = home
    mine = ask(api, h, p, [roof]).json()["id"]
    c = browser()
    token = h["Authorization"].removeprefix("Bearer ")
    for kw in ({"headers": h}, {"cookies": {"khazzan_team": token}}):
        assert c.get("/api/v1/team/requests", **kw).status_code == 401
        assert c.get(f"/api/v1/team/requests/{mine}", **kw).status_code == 401
    assert move(c, mine, "new", "done").status_code == 401
    # And a team session is not a customer.
    assert team.get("/api/v1/me", headers={"Authorization": "Bearer " + team.cookies["khazzan_team"]}).status_code == 401


def test_team_sees_and_moves_requests(api, home, team, root):  # noqa: F811
    h, p, roof, yard = home
    api.patch("/api/v1/me", headers=h, json={"name": "Sara"})
    first = ask(api, h, p, [roof, yard], note="Call first").json()["id"]
    second = report(api, h, p, roof).json()["id"]
    got = team.get("/api/v1/team/requests").json()
    assert got["counts"] == {"new": 2, "confirmed": 0, "closed": 0}
    assert [(r["id"], r["customer_name"], r["tank_count"]) for r in got["items"]] == [(first, "Sara", 2), (second, "Sara", 1)]
    one = team.get(f"/api/v1/team/requests/{first}").json()
    assert (one["customer"]["phone"], one["property"]["district"], one["note"]) == ("+966500000001", "Al Shati", "Call first")
    assert [t["name"] for t in one["tanks"]] == ["Roof", "Yard"]

    assert move(team, first, "new", "confirmed").json()["status"] == "confirmed"
    assert api.get(f"/api/v1/requests/{first}", headers=h).json()["status"] == "confirmed"
    assert code(move(team, first, "new", "cancelled")) == "request_changed"
    assert move(team, first, "confirmed", "new").json()["status"] == "new"
    move(team, first, "new", "confirmed")
    assert move(team, first, "confirmed", "done").json()["status"] == "done"
    assert code(move(team, first, "done", "new")) == "request_closed"
    api.post(f"/api/v1/requests/{second}/cancel", headers=h)
    assert code(move(team, second, "new", "confirmed")) == "request_changed"
    got = team.get("/api/v1/team/requests?view=closed").json()
    assert got["counts"]["closed"] == 2 and [r["id"] for r in got["items"]] == [second, first]
    actor = root.execute("select actor_id from khazzan.audit_log where record_id = %s and after->>'status' = 'done'", (first,)).fetchone()[0]
    assert actor == root.execute("select id from khazzan_private.team_accounts").fetchone()[0]


def test_removed_tanks_still_show(api, home, team):  # noqa: F811
    h, p, roof, _ = home
    mine = ask(api, h, p, [roof]).json()["id"]
    api.post(f"/api/v1/requests/{mine}/cancel", headers=h)
    assert api.delete(f"/api/v1/properties/{p}", headers=h).status_code == 204
    assert len(team.get(f"/api/v1/team/requests/{mine}").json()["tanks"]) == 1


def test_database_limits_the_team_too(api, home, team, root):  # noqa: F811
    h, p, roof, yard = home
    b = sign_in(api, B)
    add_property(api, b, name="Quiet")
    ask(api, h, p, [roof])
    me = str(root.execute("select id from khazzan_private.team_accounts").fetchone()[0])
    # Only the people, properties and tanks that are part of a request.
    for t in ("users", "properties", "tanks", "service_requests"):
        assert len(as_customer(me, f"select 1 from khazzan.{t}")) == 1, t
    for t in ("consents", "waiting_list", "data_requests", "audit_log"):
        assert as_customer(me, f"select 1 from khazzan.{t}") == [], t
    assert as_customer(me, "update khazzan.users set name = 'x'") == 0
    assert as_customer(me, "update khazzan.properties set name = 'x'") == 0
    assert as_customer(me, "update khazzan.tanks set name = 'x'") == 0
    for s in ("update khazzan.service_requests set note = 'x'", "delete from khazzan.service_requests",
              "select 1 from khazzan_private.team_accounts", "select khazzan_private.team_invite('x')",
              "select * from khazzan_private.team_account('hima')"):
        with pytest.raises(psycopg.errors.InsufficientPrivilege):
            as_customer(me, s)
    root.execute("update khazzan_private.team_accounts set active = false")
    assert as_customer(me, "select 1 from khazzan.service_requests") == []
    with psycopg.connect("postgresql://khazzan_api:local-only@127.0.0.1:54322/postgres") as c:
        with pytest.raises(psycopg.errors.InsufficientPrivilege):
            c.execute("select khazzan_private.team_invite('x')")
