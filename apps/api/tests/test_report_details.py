"""Contact details, address and photos on a problem report."""

import base64

import psycopg
import pytest

from test_foundation import A, B, api, as_customer, clean, code, root, sign_in  # noqa: F401
from test_requests import home, report  # noqa: F401
from test_team import no_team, team  # noqa: F401

JPEG = b"\xff\xd8\xff\xe0" + b"x" * 200


def b64(image=JPEG):
    return base64.b64encode(image).decode()


def test_details_and_photos_reach_the_team(api, home, team):  # noqa: F811
    h, p, roof, _ = home
    r = report(api, h, p, roof, contact_name=" Abu Ali ", contact_phone="٠٥٠٠٠٠٠٠٠٣", address="Street 5", photos=[b64(), b64(JPEG + b"2")])
    assert r.status_code == 201, r.text
    got = r.json()
    assert (got["contact_name"], got["contact_phone"], got["address"]) == ("Abu Ali", "+966500000003", "Street 5")
    path = f"/api/v1/requests/{got['id']}/photos/"
    first, second = (api.get(path + x, headers=h) for x in got["photos"])
    assert (first.content, second.content) == (JPEG, JPEG + b"2")
    assert first.headers["content-type"] == "image/jpeg" and first.headers["cache-control"] == "no-store"

    seen = team.get(f"/api/v1/team/requests/{got['id']}").json()
    assert (seen["contact_name"], seen["contact_phone"], seen["address"]) == ("Abu Ali", "+966500000003", "Street 5")
    assert team.get(f"/api/v1/team/requests/{got['id']}/photos/{seen['photos'][0]}").content == JPEG


def test_the_phone_app_can_leave_them_out(api, home):  # noqa: F811
    h, p, roof, _ = home
    got = report(api, h, p, roof).json()
    assert (got["contact_name"], got["contact_phone"], got["address"], got["photos"]) == (None, None, None, [])


@pytest.mark.parametrize("over", [
    {"photos": [b64()] * 4}, {"photos": [b64(b"<html>")]}, {"photos": ["not base64!"]},
    {"photos": [b64(JPEG + b"x" * 700_000)]}, {"address": "x" * 201}, {"contact_name": "x" * 101},
])
def test_wrong_details_are_refused(api, home, over):  # noqa: F811
    h, p, roof, _ = home
    assert code(report(api, h, p, roof, **over)) == "invalid_input"
    assert api.get("/api/v1/requests", headers=h).json()["items"] == []


def test_a_wrong_number_is_refused(api, home):  # noqa: F811
    h, p, roof, _ = home
    assert code(report(api, h, p, roof, contact_phone="12345")) == "invalid_phone"


def test_photos_are_private(api, home, root):  # noqa: F811
    h, p, roof, yard = home
    got = report(api, h, p, roof, photos=[b64()]).json()
    other = report(api, h, p, yard).json()
    b = sign_in(api, B)
    url = f"/api/v1/requests/{got['id']}/photos/{got['photos'][0]}"
    assert api.get(url).status_code == 401
    assert api.get(url, headers=b).status_code == 404
    assert api.get("/api/v1/team" + url.removeprefix("/api/v1"), headers=h).status_code == 401
    assert api.get(url.replace(got["id"], other["id"]), headers=h).status_code == 404
    ua, ub = (api.get("/api/v1/me", headers=x).json()["id"] for x in (h, b))
    assert as_customer(ub, "select 1 from khazzan.request_photos") == []
    add = f"insert into khazzan.request_photos (request_id, position, image) values ('{got['id']}', 2, '\\xffd8ff00')"
    for uid, s in [(ub, add), (ua, "delete from khazzan.request_photos"), (ua, "update khazzan.request_photos set position = 3"),
                   (ua, "update khazzan.service_requests set contact_phone = null")]:
        with pytest.raises(psycopg.errors.InsufficientPrivilege):
            as_customer(uid, s)


def test_photo_limit_per_customer(api, home, root):  # noqa: F811
    h, p, roof, yard = home
    uid = api.get("/api/v1/me", headers=h).json()["id"]
    for _ in range(20):
        rid = root.execute("insert into khazzan.service_requests (user_id, property_id, kind, problem, status) "
                           "values (%s, %s, 'problem', 'leak', 'done') returning id", (uid, p)).fetchone()[0]
        for n in (1, 2, 3):
            root.execute("insert into khazzan.request_photos (request_id, position, image) values (%s, %s, %s)", (rid, n, JPEG))
    assert code(report(api, h, p, roof, photos=[b64()])) == "too_many_photos"
    assert report(api, h, p, roof).status_code == 201  # Nothing half-saved, and no photos still works.
