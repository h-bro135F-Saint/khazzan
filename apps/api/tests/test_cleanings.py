"""Asking for a cleaning from the website, without signing in."""

from datetime import timedelta

import pytest

from test_foundation import A, api, clean, code, root, sign_in  # noqa: F401
from test_reports import no_attempts, send  # noqa: F401
from test_requests import SOON, TODAY
from test_team import move, no_team, team  # noqa: F401

FORM = {
    "roof_size": "small", "ground_size": "large", "disinfection": True, "preferred_on": SOON, "time_of_day": "evening",
    "contact_phone": "0500000003", "first_name": "Abu", "last_name": "Ali", "city": "khobar", "district": "Al Aqrabiyah",
    "address": "Street 5", "note": "Call first", "privacy_version": "draft-1",
}


def ask(api, h=None, **over):  # noqa: F811
    return api.post("/api/v1/cleanings", headers=h, json={**FORM, **over})


def test_anyone_can_ask_and_the_team_sees_it(api, team):  # noqa: F811
    r = ask(api)
    assert r.status_code == 201, r.text
    assert r.json()["request_number"].startswith("KR-") and r.json()["id"] is None
    row = team.get("/api/v1/team/requests").json()["items"][0]
    assert (row["kind"], row["customer_name"], row["tank_count"], row["preferred_on"]) == ("cleaning", "Abu Ali", 2, SOON)
    got = team.get(f"/api/v1/team/requests/{row['id']}").json()
    assert (got["tank_type"], got["size_band"], got["ground_size_band"]) == ("rooftop", "small", "large")
    assert (got["time_of_day"], got["disinfection"], got["note"], got["problem"]) == ("evening", True, "Call first", None)
    assert move(team, row["id"], "new", "confirmed").json()["status"] == "confirmed"


def test_one_tank(api, team):  # noqa: F811
    assert ask(api, roof_size=None, note=None).status_code == 201
    row = team.get("/api/v1/team/requests").json()["items"][0]
    got = team.get(f"/api/v1/team/requests/{row['id']}").json()
    assert (row["tank_count"], got["tank_type"], got["size_band"], got["ground_size_band"]) == (1, "ground", "large", None)


def test_signed_in_it_joins_their_own_list(api):  # noqa: F811
    h = sign_in(api, A)
    got = api.get(f"/api/v1/requests/{ask(api, h).json()['id']}", headers=h).json()
    assert (got["kind"], got["property_name"], got["ground_size_band"]) == ("cleaning", "Al Aqrabiyah", "large")
    assert api.post(f"/api/v1/requests/{got['id']}/cancel", headers=h).json()["status"] == "cancelled"
    assert api.get("/api/v1/requests").status_code == 401


@pytest.mark.parametrize("over, want", [
    ({"roof_size": None, "ground_size": None}, "invalid_input"), ({"preferred_on": str(TODAY)}, "date_not_available"),
    ({"preferred_on": str(TODAY + timedelta(days=91))}, "date_not_available"), ({"time_of_day": None}, "invalid_input"),
    ({"contact_phone": "123"}, "invalid_phone"), ({"address": " "}, "invalid_input"), ({"kind": "problem"}, "invalid_input"),
])
def test_wrong_requests_are_refused(api, root, over, want):  # noqa: F811
    assert code(ask(api, **over)) == want
    assert root.execute("select count(*) from khazzan.service_requests").fetchone()[0] == 0


def test_the_hourly_limit_is_shared_with_reports(api):  # noqa: F811
    assert [send(api).status_code for _ in range(5)] + [ask(api).status_code for _ in range(6)] == [201] * 10 + [429]
