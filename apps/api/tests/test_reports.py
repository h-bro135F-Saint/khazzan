"""Reports from people who are not signed in."""

import pytest

from test_foundation import A, B, api, clean, code, root, sign_in  # noqa: F401
from test_report_details import JPEG, b64
from test_requests import home  # noqa: F401
from test_team import move, no_team, team  # noqa: F401

FORM = {
    "tank_type": "rooftop", "size_band": "small", "contact_phone": "0500000003", "first_name": "Abu", "last_name": "Ali",
    "city": "dammam", "district": "Al Shati", "address": "Street 5", "material": "plastic", "requester": "tenant",
    "problem": "leak", "note": "It drips", "privacy_version": "draft-1",
}


@pytest.fixture(autouse=True)
def no_attempts(root):  # noqa: F811
    root.execute("truncate khazzan_private.report_attempts")


def send(api, h=None, **over):  # noqa: F811
    return api.post("/api/v1/reports", headers=h, json={**FORM, **over})


def test_anyone_can_report_and_the_team_sees_it(api, team):  # noqa: F811
    r = send(api, contact_email="a@example.com", photos=[b64()])
    assert r.status_code == 201, r.text
    assert r.json()["request_number"].startswith("KR-") and r.json()["id"] is None
    row = team.get("/api/v1/team/requests").json()["items"][0]
    assert (row["customer_name"], row["district"], row["tank_count"]) == ("Abu Ali", "Al Shati", 1)
    got = team.get(f"/api/v1/team/requests/{row['id']}").json()
    assert got["customer"] is None and got["property"] is None and got["tanks"] == []
    want = {k: v for k, v in FORM.items() if k not in ("first_name", "last_name", "contact_phone", "privacy_version")}
    assert {k: got[k] for k in want} == want
    assert (got["contact_name"], got["contact_phone"], got["contact_email"]) == ("Abu Ali", "+966500000003", "a@example.com")
    assert team.get(f"/api/v1/team/requests/{row['id']}/photos/{got['photos'][0]}").content == JPEG
    assert move(team, row["id"], "new", "confirmed").json()["status"] == "confirmed"


def test_an_open_report_is_hidden_from_customers(api, team):  # noqa: F811
    send(api, photos=[b64()])
    row = team.get("/api/v1/team/requests").json()["items"][0]
    photo = team.get(f"/api/v1/team/requests/{row['id']}").json()["photos"][0]
    h = sign_in(api, A)
    assert api.get("/api/v1/requests", headers=h).json()["items"] == []
    for path in ("", f"/photos/{photo}"):
        assert api.get(f"/api/v1/requests/{row['id']}{path}", headers=h).status_code == 404


def test_signed_in_it_joins_their_own_list(api, home):  # noqa: F811
    h, p, roof, _ = home
    r = send(api, h)
    got = api.get(f"/api/v1/requests/{r.json()['id']}", headers=h).json()
    assert (got["property_name"], got["tanks"], got["property_id"]) == ("Al Shati", [], None)
    assert api.post(f"/api/v1/requests/{got['id']}/cancel", headers=h).json()["status"] == "cancelled"
    got = api.get(f"/api/v1/requests/{send(api, h, tank_id=roof).json()['id']}", headers=h).json()
    assert (got["property_id"], [t["id"] for t in got["tanks"]]) == (p, [roof])
    assert code(send(api, h, tank_id=roof)) == "already_requested"


def test_only_your_own_tank_and_a_real_sign_in(api, home):  # noqa: F811
    _, _, roof, _ = home
    assert code(send(api, tank_id=roof)) == "not_found"
    assert code(send(api, sign_in(api, B), tank_id=roof)) == "not_found"
    assert code(send(api, {"Authorization": "Bearer x"})) == "signed_out"


@pytest.mark.parametrize("over, want", [
    ({"contact_phone": "123"}, "invalid_phone"), ({"contact_email": "x"}, "invalid_input"), ({"city": "riyadh"}, "invalid_input"),
    ({"note": " "}, "invalid_input"), ({"address": None}, "invalid_input"), ({"tank_type": None}, "invalid_input"),
    ({"photos": [b64(b"<html>")]}, "invalid_input"), ({"status": "done"}, "invalid_input"),
])
def test_wrong_reports_are_refused(api, root, over, want):  # noqa: F811
    assert code(send(api, **over)) == want
    assert root.execute("select count(*) from khazzan.service_requests").fetchone()[0] == 0


def test_ten_an_hour_from_one_address(api, root):  # noqa: F811
    assert [send(api).status_code for _ in range(11)] == [201] * 10 + [429]
    assert root.execute("select count(*) from khazzan_private.report_attempts where ip_hash ~ '^[0-9a-f]{64}$'").fetchone()[0] == 10


def test_photo_limit_for_everyone_not_signed_in(api, root):  # noqa: F811
    send(api)
    root.execute("""insert into khazzan.service_requests (kind, problem, contact_name, contact_phone, city, district, address, tank_type, size_band, privacy_version)
        select 'problem', 'leak', 'x', '+966500000003', 'dammam', 'x', 'x', 'ground', 'small', 'x' from generate_series(1, 199)""")
    root.execute("insert into khazzan.request_photos (request_id, position, image) select id, 1, %s from khazzan.service_requests", (JPEG,))
    assert code(send(api, photos=[b64()])) == "too_many_photos"
    assert send(api).status_code == 201
