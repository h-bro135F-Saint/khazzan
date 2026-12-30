from datetime import date
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Query, Response
from psycopg import sql
from pydantic import AfterValidator, Base64Bytes, BaseModel, ConfigDict, Field, StringConstraints, model_validator

from .auth import Caller, Me, saudi_mobile
from .errors import ApiError

router = APIRouter()

Lat = Annotated[float, Field(ge=-90, le=90)]
Lng = Annotated[float, Field(ge=-180, le=180)]
Limit = Annotated[int, Query(ge=1, le=100)]
Offset = Annotated[int, Query(ge=0)]


def text(limit: int):
    return Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=limit)]


class Body(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Patch(Body):
    """Only the fields sent are changed. Fields in `_required` cannot be null."""

    _required: frozenset[str] = frozenset()

    @model_validator(mode="after")
    def check(self):
        if not self.model_fields_set:
            raise ValueError("nothing to change")
        for f in self.model_fields_set & type(self)._required.default:
            if getattr(self, f) is None:
                raise ValueError(f"{f} cannot be empty")
        return self

    def changes(self) -> dict:
        return self.model_dump(exclude_unset=True)


def _insert(me: Me, table: str, values: dict) -> dict:
    q = sql.SQL("insert into khazzan.{} ({}) values ({}) returning id").format(
        sql.Identifier(table), sql.SQL(", ").join(map(sql.Identifier, values)),
        sql.SQL(", ").join(sql.Placeholder() * len(values)),
    )
    return me.conn.execute(q, list(values.values())).fetchone()


def _update(me: Me, table: str, id_: UUID | str, values: dict) -> None:
    q = sql.SQL("update khazzan.{} set {} where id = %s").format(
        sql.Identifier(table),
        sql.SQL(", ").join(sql.SQL("{} = %s").format(sql.Identifier(k)) for k in values),
    )
    if me.conn.execute(q, [*values.values(), id_]).rowcount == 0:
        raise ApiError(404, "not_found")


def _need_consent(me: Me) -> None:
    if not me.conn.execute("select khazzan_private.has_service_consent() as ok").fetchone()["ok"]:
        raise ApiError(403, "consent_required")


# ---------------------------------------------------------------- account

class MePatch(Patch):
    _required = frozenset({"name", "language"})
    name: text(100) | None = None
    language: Literal["ar", "en"] | None = None


class ConsentIn(Body):
    purpose: Literal["service", "marketing"]
    version: text(40)
    given: bool


class DataRequestIn(Body):
    type: Literal["export", "delete"]


@router.get("/me", tags=["Account"])
def get_me(me: Me) -> dict:
    row = me.conn.execute(
        """select u.id, u.phone, u.name, u.language, u.role,
             coalesce((select jsonb_object_agg(purpose, version) from khazzan.consents c
                       where c.user_id = u.id and withdrawn_at is null), '{}') as consents
           from khazzan.users u where u.id = auth.uid()"""
    ).fetchone()
    return row


@router.patch("/me", tags=["Account"])
def patch_me(body: MePatch, me: Me) -> dict:
    _update(me, "users", me.id, body.changes())
    return get_me(me)


@router.post("/me/consents", tags=["Account"])
def set_consent(body: ConsentIn, me: Me) -> dict:
    """Gives or withdraws a consent. Older rows stay, as proof of what was agreed."""
    current = me.conn.execute(
        "select version from khazzan.consents where user_id = auth.uid() and purpose = %s and withdrawn_at is null",
        (body.purpose,),
    ).fetchone()
    if not (body.given and current and current["version"] == body.version):
        me.conn.execute(
            "update khazzan.consents set withdrawn_at = now() "
            "where user_id = auth.uid() and purpose = %s and withdrawn_at is null", (body.purpose,),
        )
        if body.given:
            _insert(me, "consents", {"user_id": me.id, "purpose": body.purpose, "version": body.version})
    return get_me(me)


@router.post("/me/data-requests", status_code=201, tags=["Account"])
def request_data(body: DataRequestIn, me: Me) -> dict:
    row = _insert(me, "data_requests", {"user_id": me.id, "type": body.type})
    return me.conn.execute(
        "select id, type, status, due_on from khazzan.data_requests where id = %s", (row["id"],)
    ).fetchone()


# --------------------------------------------------------------- coverage

class WaitingIn(Body):
    latitude: Lat
    longitude: Lng
    city: text(80) | None = None


@router.get("/zones/check", tags=["Coverage"])
def check_zone(me: Me, latitude: Annotated[float, Query(ge=-90, le=90)],
               longitude: Annotated[float, Query(ge=-180, le=180)]) -> dict:
    zone = me.conn.execute(
        "select id, name_ar, name_en from khazzan.service_zones where id = khazzan.zone_at(%s, %s)",
        (latitude, longitude),
    ).fetchone()
    return {"available": zone is not None, "zone": zone}


@router.post("/waiting-list", status_code=201, tags=["Coverage"])
def join_waiting_list(body: WaitingIn, me: Me) -> dict:
    _need_consent(me)
    me.conn.execute(
        """insert into khazzan.waiting_list (user_id, latitude, longitude, city) values (auth.uid(), %s, %s, %s)
           on conflict (user_id) do update
           set latitude = excluded.latitude, longitude = excluded.longitude, city = excluded.city""",
        (body.latitude, body.longitude, body.city),
    )
    return {"joined": True}


@router.get("/tank-size-bands", tags=["Coverage"])
def size_bands(me: Me) -> dict:
    return {"items": me.conn.execute(
        "select type, band, min_litres, max_litres from khazzan.tank_size_bands order by type, min_litres"
    ).fetchall()}


# ------------------------------------------------------------- properties

PropertyType = Literal["villa", "apartment", "building", "other"]


class PropertyIn(Body):
    name: text(80)
    type: PropertyType
    district: text(120)
    latitude: Lat
    longitude: Lng
    access_notes: text(500) | None = None


class PropertyPatch(Patch):
    _required = frozenset({"name", "type", "district", "latitude", "longitude"})
    name: text(80) | None = None
    type: PropertyType | None = None
    district: text(120) | None = None
    latitude: Lat | None = None
    longitude: Lng | None = None
    access_notes: text(500) | None = None


_PROPERTY = """
  select p.id, p.name, p.type, p.district, p.latitude, p.longitude, p.access_notes, p.created_at,
    jsonb_build_object('id', z.id, 'name_ar', z.name_ar, 'name_en', z.name_en) as zone,
    (select count(*) from khazzan.tanks t where t.property_id = p.id and t.archived_at is null) as tank_count
  from khazzan.properties p left join khazzan.service_zones z on z.id = p.zone_id
  where p.owner_id = auth.uid() and p.archived_at is null"""


@router.get("/properties", tags=["Properties"])
def list_properties(me: Me, limit: Limit = 50, offset: Offset = 0) -> dict:
    return {"items": me.conn.execute(
        _PROPERTY + " order by p.created_at, p.id limit %s offset %s", (limit, offset)).fetchall()}


@router.get("/properties/{id}", tags=["Properties"])
def get_property(id: UUID, me: Me) -> dict:
    row = me.conn.execute(_PROPERTY + " and p.id = %s", (id,)).fetchone()
    if not row:
        raise ApiError(404, "not_found")
    return row


@router.post("/properties", status_code=201, tags=["Properties"])
def add_property(body: PropertyIn, me: Me) -> dict:
    _need_consent(me)
    row = _insert(me, "properties", {"owner_id": me.id, **body.model_dump()})
    return get_property(row["id"], me)


@router.patch("/properties/{id}", tags=["Properties"])
def patch_property(id: UUID, body: PropertyPatch, me: Me) -> dict:
    get_property(id, me)
    _update(me, "properties", id, body.changes())
    return get_property(id, me)


@router.delete("/properties/{id}", status_code=204, tags=["Properties"])
def archive_property(id: UUID, me: Me) -> None:
    """Archives the property and its tanks. Nothing is erased."""
    get_property(id, me)
    me.conn.execute("update khazzan.properties set archived_at = now() where id = %s", (id,))


# ------------------------------------------------------------------ tanks

TankType = Literal["rooftop", "ground"]
Band = Literal["small", "medium", "large"]
Material = Literal["plastic", "fiberglass", "concrete", "steel", "other", "unknown"]
Litres = Annotated[int, Field(ge=100, le=1_000_000)]
Year = Annotated[int, Field(ge=1950, le=2100)]


class TankIn(Body):
    property_id: UUID
    name: text(80)
    type: TankType
    # Give litres when known; the band then follows from it.
    size_band: Band | None = None
    litres: Litres | None = None
    material: Material = "unknown"
    location_note: text(200) | None = None
    installed_year: Year | None = None
    last_cleaned_on: date | None = None

    @model_validator(mode="after")
    def size_known(self):
        if self.size_band is None and self.litres is None:
            raise ValueError("size_band or litres is needed")
        return self


class TankPatch(Patch):
    _required = frozenset({"name", "type", "size_band", "material"})
    name: text(80) | None = None
    type: TankType | None = None
    size_band: Band | None = None
    litres: Litres | None = None
    material: Material | None = None
    location_note: text(200) | None = None
    installed_year: Year | None = None
    last_cleaned_on: date | None = None


class ReminderIn(Body):
    reminder_on: date | None


_TANK = """
  select t.id, t.tank_number, t.property_id, t.name, t.type, t.size_band, t.litres, t.material,
    t.location_note, t.installed_year, t.last_cleaned_on, t.last_cleaned_source,
    t.reminder_on, t.reminder_source, t.created_at
  from khazzan.tanks t join khazzan.properties p on p.id = t.property_id
  where p.owner_id = auth.uid() and t.archived_at is null"""


@router.get("/tanks", tags=["Tanks"])
def list_tanks(me: Me, property_id: UUID | None = None, limit: Limit = 50, offset: Offset = 0) -> dict:
    return {"items": me.conn.execute(
        _TANK + " and (%s::uuid is null or t.property_id = %s) order by t.created_at, t.id limit %s offset %s",
        (property_id, property_id, limit, offset)).fetchall()}


@router.get("/tanks/{id}", tags=["Tanks"])
def get_tank(id: UUID, me: Me) -> dict:
    row = me.conn.execute(_TANK + " and t.id = %s", (id,)).fetchone()
    if not row:
        raise ApiError(404, "not_found")
    return row


@router.post("/tanks", status_code=201, tags=["Tanks"])
def add_tank(body: TankIn, me: Me) -> dict:
    _need_consent(me)
    get_property(body.property_id, me)
    row = _insert(me, "tanks", body.model_dump())
    return get_tank(row["id"], me)


@router.patch("/tanks/{id}", tags=["Tanks"])
def patch_tank(id: UUID, body: TankPatch, me: Me) -> dict:
    get_tank(id, me)
    changes = body.changes()
    if "size_band" in changes and "litres" not in changes:
        changes["litres"] = None  # A band chosen by hand replaces the old volume.
    _update(me, "tanks", id, changes)
    return get_tank(id, me)


@router.put("/tanks/{id}/reminder", tags=["Tanks"])
def set_reminder(id: UUID, body: ReminderIn, me: Me) -> dict:
    get_tank(id, me)
    _update(me, "tanks", id, {"reminder_on": body.reminder_on})
    return get_tank(id, me)


@router.delete("/tanks/{id}", status_code=204, tags=["Tanks"])
def archive_tank(id: UUID, me: Me) -> None:
    get_tank(id, me)
    me.conn.execute("update khazzan.tanks set archived_at = now() where id = %s", (id,))


# -------------------------------------------------------------- requests

def _small_jpeg(image: bytes) -> bytes:
    if len(image) > 700_000 or not image.startswith(b"\xff\xd8\xff"):
        raise ValueError("a photo must be a JPEG of at most 700 kB")
    return image


Photo = Annotated[Base64Bytes, AfterValidator(_small_jpeg)]


class RequestIn(Body):
    """Asks for a cleaning, or reports a problem with one tank."""

    kind: Literal["cleaning", "problem"]
    property_id: UUID
    tank_ids: Annotated[list[UUID], Field(min_length=1, max_length=20)]
    preferred_on: date | None = None
    time_of_day: Literal["morning", "afternoon", "evening"] | None = None
    disinfection: bool = False
    problem: Literal["leak", "dirty", "smell", "cover", "other"] | None = None
    note: text(500) | None = None
    # Who to contact about this request, when it isn't the account's own name and number.
    contact_name: text(100) | None = None
    contact_phone: text(30) | None = None
    address: text(200) | None = None
    photos: Annotated[list[Photo], Field(max_length=3)] = []

    @model_validator(mode="after")
    def fits_kind(self):
        if self.kind == "cleaning":
            if self.preferred_on is None or self.time_of_day is None or self.problem:
                raise ValueError("a cleaning needs a date and a time of day")
        elif not self.problem or self.preferred_on or self.time_of_day or self.disinfection or len(self.tank_ids) != 1:
            raise ValueError("a report needs one tank and a problem")
        elif self.problem == "other" and not self.note:
            raise ValueError("describe the problem")
        return self


_REQUEST = """
  select r.id, r.request_number, r.kind, r.status, r.property_id, r.preferred_on,
    -- An open report has no saved property. Older phone apps still expect a name and a list.
    coalesce(p.name, r.district) as property_name,
    r.time_of_day, r.disinfection, r.problem, r.note, r.contact_name, r.contact_phone, r.contact_email, r.city, r.district, r.address,
    r.requester, r.tank_type, r.size_band, r.ground_size_band, r.material, r.created_at,
    coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'type', t.type) order by t.created_at, t.id)
     from khazzan.service_request_tanks k join khazzan.tanks t on t.id = k.tank_id where k.request_id = r.id), '[]') as tanks,
    array(select f.id from khazzan.request_photos f where f.request_id = r.id order by f.position) as photos
  from khazzan.service_requests r left join khazzan.properties p on p.id = r.property_id
  where r.user_id = auth.uid()"""


@router.get("/requests", tags=["Requests"])
def list_requests(me: Me, limit: Limit = 50, offset: Offset = 0) -> dict:
    return {"items": me.conn.execute(
        _REQUEST + " order by r.status in ('new', 'confirmed') desc, r.created_at desc, r.id limit %s offset %s",
        (limit, offset)).fetchall()}


@router.get("/requests/{id}", tags=["Requests"])
def get_request(id: UUID, me: Me) -> dict:
    row = me.conn.execute(_REQUEST + " and r.id = %s", (id,)).fetchone()
    if not row:
        raise ApiError(404, "not_found")
    return row


@router.post("/requests", status_code=201, tags=["Requests"])
def add_request(body: RequestIn, me: Me) -> dict:
    _need_consent(me)
    get_property(body.property_id, me)
    # A fixed order, so two requests at once can't block each other.
    tank_ids = sorted(set(body.tank_ids))
    for tank_id in tank_ids:
        if get_tank(tank_id, me)["property_id"] != body.property_id:
            raise ApiError(404, "not_found")
    values = body.model_dump(exclude={"tank_ids", "photos"})
    if body.contact_phone:
        values["contact_phone"] = saudi_mobile(body.contact_phone)
    row = _insert(me, "service_requests", {"user_id": me.id, **values})
    for tank_id in tank_ids:
        me.conn.execute(
            "insert into khazzan.service_request_tanks (request_id, tank_id) values (%s, %s)", (row["id"], tank_id))
    for position, image in enumerate(body.photos, 1):
        me.conn.execute("insert into khazzan.request_photos (request_id, position, image) values (%s, %s, %s)",
                        (row["id"], position, image))
    return get_request(row["id"], me)


def photo_response(me: Caller, id: UUID, photo: UUID) -> Response:
    row = me.conn.execute(
        "select image from khazzan.request_photos where id = %s and request_id = %s", (photo, id)).fetchone()
    if not row:
        raise ApiError(404, "not_found")
    return Response(row["image"], media_type="image/jpeg",
                    headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"})


@router.get("/requests/{id}/photos/{photo}", tags=["Requests"], response_class=Response)
def get_photo(id: UUID, photo: UUID, me: Me) -> Response:
    return photo_response(me, id, photo)


@router.post("/requests/{id}/cancel", tags=["Requests"])
def cancel_request(id: UUID, me: Me) -> dict:
    if get_request(id, me)["status"] not in ("new", "confirmed"):
        raise ApiError(409, "request_closed")
    _update(me, "service_requests", id, {"status": "cancelled"})
    return get_request(id, me)
