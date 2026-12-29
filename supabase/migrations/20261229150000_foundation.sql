-- Khazzan foundation: accounts, consent, coverage, properties and tanks.
-- Plain PostgreSQL plus auth.uid() / auth.jwt(), so it also runs on a
-- self-hosted Supabase inside Saudi Arabia if hosting has to move.
-- Everything lives in its own schemas, so another app can share the database.

create schema khazzan;
create schema khazzan_private;
revoke all on schema khazzan, khazzan_private from public;

-- New tables start closed. Each grant below is deliberate.
alter default privileges in schema khazzan revoke all on tables from anon, authenticated;
alter default privileges in schema khazzan revoke all on sequences from anon, authenticated;
alter default privileges in schema khazzan revoke execute on functions from public, anon, authenticated;

create type khazzan.user_role as enum ('customer', 'technician', 'provider_manager', 'admin');
create type khazzan.account_status as enum ('active', 'suspended', 'deleted');
create type khazzan.app_language as enum ('ar', 'en');
create type khazzan.consent_purpose as enum ('service', 'marketing');
create type khazzan.property_type as enum ('villa', 'apartment', 'building', 'other');
create type khazzan.tank_type as enum ('rooftop', 'ground');
create type khazzan.size_band as enum ('small', 'medium', 'large');
create type khazzan.tank_material as enum ('plastic', 'fiberglass', 'concrete', 'steel', 'other', 'unknown');
create type khazzan.cleaning_source as enum ('customer', 'verified_job');
create type khazzan.reminder_source as enum ('default', 'customer', 'technician');
create type khazzan.data_request_type as enum ('export', 'delete');
create type khazzan.data_request_status as enum ('open', 'done', 'rejected');

-- ---------------------------------------------------------------- tables

create table khazzan.users (
  id uuid primary key default gen_random_uuid(),
  phone text not null unique,
  name text check (char_length(name) between 1 and 100),
  language khazzan.app_language not null default 'ar',
  role khazzan.user_role not null default 'customer',
  status khazzan.account_status not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table khazzan.consents (
  id bigint generated always as identity primary key,
  user_id uuid not null references khazzan.users (id),
  purpose khazzan.consent_purpose not null,
  version text not null check (char_length(version) between 1 and 40),
  given_at timestamptz not null default now(),
  withdrawn_at timestamptz
);
create unique index consents_one_active on khazzan.consents (user_id, purpose) where withdrawn_at is null;

create table khazzan.regions (
  id smallint primary key,
  name_ar text not null,
  name_en text not null
);

create table khazzan.cities (
  id smallint primary key,
  region_id smallint not null references khazzan.regions (id),
  name_ar text not null,
  name_en text not null
);
create index cities_region on khazzan.cities (region_id);

create table khazzan.service_zones (
  id smallint primary key,
  city_id smallint not null references khazzan.cities (id),
  name_ar text not null,
  name_en text not null,
  -- Points are (longitude, latitude).
  boundary polygon not null,
  active boolean not null default false
);
create index service_zones_city on khazzan.service_zones (city_id);

create table khazzan.properties (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references khazzan.users (id),
  zone_id smallint not null references khazzan.service_zones (id),
  name text not null check (char_length(name) between 1 and 80),
  type khazzan.property_type not null,
  district text not null check (char_length(district) between 1 and 120),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  access_notes text check (char_length(access_notes) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz
);
create index properties_owner on khazzan.properties (owner_id) where archived_at is null;
create index properties_zone on khazzan.properties (zone_id);

create table khazzan.tank_size_bands (
  type khazzan.tank_type not null,
  band khazzan.size_band not null,
  min_litres integer not null check (min_litres > 0),
  max_litres integer check (max_litres >= min_litres),
  primary key (type, band)
);

create sequence khazzan.tank_number_seq start 1001;

create table khazzan.tanks (
  id uuid primary key default gen_random_uuid(),
  tank_number text not null unique default ('KZ-' || nextval('khazzan.tank_number_seq')),
  property_id uuid not null references khazzan.properties (id),
  name text not null check (char_length(name) between 1 and 80),
  type khazzan.tank_type not null,
  size_band khazzan.size_band not null,
  litres integer check (litres between 100 and 1000000),
  material khazzan.tank_material not null default 'unknown',
  location_note text check (char_length(location_note) <= 200),
  installed_year smallint check (installed_year between 1950 and 2100),
  last_cleaned_on date,
  last_cleaned_source khazzan.cleaning_source,
  reminder_on date,
  reminder_source khazzan.reminder_source,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  foreign key (type, size_band) references khazzan.tank_size_bands (type, band),
  check ((last_cleaned_on is null) = (last_cleaned_source is null)),
  check ((reminder_on is null) = (reminder_source is null))
);
create index tanks_property on khazzan.tanks (property_id) where archived_at is null;
create index tanks_band on khazzan.tanks (type, size_band);

create table khazzan.waiting_list (
  id bigint generated always as identity primary key,
  user_id uuid not null unique references khazzan.users (id),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  city text check (char_length(city) <= 80),
  created_at timestamptz not null default now()
);

create table khazzan.data_requests (
  id bigint generated always as identity primary key,
  user_id uuid not null references khazzan.users (id),
  type khazzan.data_request_type not null,
  status khazzan.data_request_status not null default 'open',
  created_at timestamptz not null default now(),
  due_on date not null default (current_date + 30)
);
create unique index data_requests_one_open on khazzan.data_requests (user_id, type) where status = 'open';

create table khazzan.audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  table_name text not null,
  record_id text not null,
  before jsonb,
  after jsonb,
  ip_address inet,
  at timestamptz not null default now()
);
create index audit_log_record on khazzan.audit_log (table_name, record_id, at desc);

create table khazzan_private.otp_attempts (
  phone_hash text not null,
  kind text not null check (kind in ('request', 'verify')),
  at timestamptz not null default now()
);
create index otp_attempts_lookup on khazzan_private.otp_attempts (phone_hash, kind, at);

-- ------------------------------------------------------------- functions

-- Active account of any role.
create function khazzan_private.is_active() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from khazzan.users where id = (select auth.uid()) and status = 'active');
$$;

-- Admin rights need a second sign-in factor (aal2), not only the role.
create function khazzan_private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select auth.jwt()) ->> 'aal', '') = 'aal2'
    and exists (select 1 from khazzan.users
                where id = (select auth.uid()) and role = 'admin' and status = 'active');
$$;

create function khazzan_private.has_service_consent() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from khazzan.consents
                 where user_id = (select auth.uid()) and purpose = 'service' and withdrawn_at is null);
$$;

create function khazzan_private.owns_property(p_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from khazzan.properties
                 where id = p_id and owner_id = (select auth.uid()) and archived_at is null);
$$;

create function khazzan_private.touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- The active zone containing a point, or null.
create function khazzan.zone_at(p_lat double precision, p_lng double precision) returns smallint
language sql stable set search_path = '' as $$
  select id from khazzan.service_zones
  where active and boundary operator(pg_catalog.@>) point(p_lng, p_lat)
  order by id limit 1;
$$;

create function khazzan_private.set_property_zone() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.zone_id := khazzan.zone_at(new.latitude, new.longitude);
  if new.zone_id is null then
    raise exception 'outside_service_area' using errcode = 'KZ001';
  end if;
  return new;
end $$;

-- Derives the size band from litres, labels dates by who gave them, and sets
-- the default reminder: six months after the last cleaning (requirement D11).
create function khazzan_private.prepare_tank() returns trigger
language plpgsql set search_path = '' as $$
declare
  by_customer boolean := current_user = 'authenticated';
begin
  if new.litres is not null then
    select band into new.size_band from khazzan.tank_size_bands
    where type = new.type and new.litres between min_litres and coalesce(max_litres, 2147483647);
  end if;
  if new.last_cleaned_on > (now() at time zone 'Asia/Riyadh')::date then
    raise exception 'last_cleaned_in_future' using errcode = 'KZ002';
  end if;
  if by_customer then
    if tg_op = 'UPDATE' and old.last_cleaned_source = 'verified_job'
       and new.last_cleaned_on is distinct from old.last_cleaned_on then
      raise exception 'last_cleaned_verified' using errcode = 'KZ003';
    end if;
    if tg_op = 'INSERT' or new.last_cleaned_on is distinct from old.last_cleaned_on then
      new.last_cleaned_source := case when new.last_cleaned_on is null then null
                                      else 'customer'::khazzan.cleaning_source end;
    end if;
    if tg_op = 'UPDATE' and new.reminder_on is distinct from old.reminder_on then
      new.reminder_source := case when new.reminder_on is null then null
                                  else 'customer'::khazzan.reminder_source end;
      return new;
    end if;
  end if;
  if (tg_op = 'INSERT' and new.reminder_on is null)
     or (tg_op = 'UPDATE' and new.last_cleaned_on is distinct from old.last_cleaned_on
         and old.reminder_source is distinct from 'customer') then
    new.reminder_on := (new.last_cleaned_on + interval '6 months')::date;
    new.reminder_source := case when new.reminder_on is null then null
                                else 'default'::khazzan.reminder_source end;
  end if;
  return new;
end $$;

create function khazzan_private.archive_property_tanks() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update khazzan.tanks set archived_at = new.archived_at
  where property_id = new.id and archived_at is null;
  return new;
end $$;

create function khazzan_private.audit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
begin
  insert into khazzan.audit_log (actor_id, action, table_name, record_id, before, after, ip_address)
  values ((select auth.uid()), lower(tg_op), tg_table_name, coalesce(n, o) ->> 'id', o, n,
          nullif(current_setting('khazzan.ip', true), '')::inet);
  return null;
end $$;

create trigger touch before update on khazzan.users for each row execute function khazzan_private.touch();
create trigger touch before update on khazzan.properties for each row execute function khazzan_private.touch();
create trigger touch before update on khazzan.tanks for each row execute function khazzan_private.touch();
create trigger zone before insert or update of latitude, longitude on khazzan.properties
  for each row execute function khazzan_private.set_property_zone();
create trigger prepare before insert or update on khazzan.tanks
  for each row execute function khazzan_private.prepare_tank();
create trigger archive_tanks after update of archived_at on khazzan.properties
  for each row when (old.archived_at is null and new.archived_at is not null)
  execute function khazzan_private.archive_property_tanks();

create trigger audit after insert or update or delete on khazzan.users for each row execute function khazzan_private.audit();
create trigger audit after insert or update or delete on khazzan.consents for each row execute function khazzan_private.audit();
create trigger audit after insert or update or delete on khazzan.properties for each row execute function khazzan_private.audit();
create trigger audit after insert or update or delete on khazzan.tanks for each row execute function khazzan_private.audit();
create trigger audit after insert or update or delete on khazzan.data_requests for each row execute function khazzan_private.audit();

-- True when this phone may ask for (or try) another code: 5 requests an hour,
-- 5 tries per 15 minutes. The number itself is not stored.
create function khazzan_private.otp_allow(p_phone text, p_kind text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  h text := encode(sha256(convert_to(p_phone, 'UTF8')), 'hex');
  span interval := case p_kind when 'request' then interval '1 hour' else interval '15 minutes' end;
begin
  perform pg_advisory_xact_lock(hashtextextended(h || p_kind, 0));
  delete from khazzan_private.otp_attempts where at < now() - interval '1 day';
  if (select count(*) from khazzan_private.otp_attempts
      where phone_hash = h and kind = p_kind and at > now() - span) >= 5 then
    return false;
  end if;
  insert into khazzan_private.otp_attempts (phone_hash, kind) values (h, p_kind);
  return true;
end $$;

-- ------------------------------------------------------- access rules

alter table khazzan.users enable row level security;
alter table khazzan.consents enable row level security;
alter table khazzan.regions enable row level security;
alter table khazzan.cities enable row level security;
alter table khazzan.service_zones enable row level security;
alter table khazzan.properties enable row level security;
alter table khazzan.tank_size_bands enable row level security;
alter table khazzan.tanks enable row level security;
alter table khazzan.waiting_list enable row level security;
alter table khazzan.data_requests enable row level security;
alter table khazzan.audit_log enable row level security;
alter table khazzan_private.otp_attempts enable row level security;

grant usage on schema khazzan, khazzan_private to authenticated;
revoke execute on all functions in schema khazzan_private from public;
grant execute on function khazzan_private.is_active(), khazzan_private.is_admin(), khazzan_private.has_service_consent(),
  khazzan_private.owns_property(uuid) to authenticated;
grant execute on function khazzan.zone_at(double precision, double precision) to authenticated;

-- Column lists are the point: a customer cannot change a role, an owner,
-- a zone, or the source of a date.
grant select on khazzan.users to authenticated;
grant update (name, language) on khazzan.users to authenticated;
grant select on khazzan.consents to authenticated;
grant insert (user_id, purpose, version) on khazzan.consents to authenticated;
grant update (withdrawn_at) on khazzan.consents to authenticated;
grant select on khazzan.regions, khazzan.cities, khazzan.service_zones, khazzan.tank_size_bands to authenticated;
grant select on khazzan.properties to authenticated;
grant insert (owner_id, name, type, district, latitude, longitude, access_notes) on khazzan.properties to authenticated;
grant update (name, type, district, latitude, longitude, access_notes, archived_at) on khazzan.properties to authenticated;
grant select on khazzan.tanks to authenticated;
grant insert (property_id, name, type, size_band, litres, material, location_note, installed_year, last_cleaned_on)
  on khazzan.tanks to authenticated;
grant update (name, type, size_band, litres, material, location_note, installed_year, last_cleaned_on, reminder_on, archived_at)
  on khazzan.tanks to authenticated;
grant usage on sequence khazzan.tank_number_seq to authenticated;
grant select on khazzan.waiting_list to authenticated;
grant insert (user_id, latitude, longitude, city) on khazzan.waiting_list to authenticated;
grant update (latitude, longitude, city) on khazzan.waiting_list to authenticated;
grant select on khazzan.data_requests to authenticated;
grant insert (user_id, type) on khazzan.data_requests to authenticated;
grant select on khazzan.audit_log to authenticated;

create policy read on khazzan.users for select to authenticated
  using (id = (select auth.uid()) or (select khazzan_private.is_admin()));
create policy edit on khazzan.users for update to authenticated
  using (id = (select auth.uid()) and status = 'active') with check (id = (select auth.uid()));

create policy read on khazzan.consents for select to authenticated
  using (user_id = (select auth.uid()) or (select khazzan_private.is_admin()));
create policy give on khazzan.consents for insert to authenticated
  with check (user_id = (select auth.uid()) and (select khazzan_private.is_active()));
create policy withdraw on khazzan.consents for update to authenticated
  using (user_id = (select auth.uid()) and withdrawn_at is null) with check (user_id = (select auth.uid()));

create policy read on khazzan.regions for select to authenticated using (true);
create policy read on khazzan.cities for select to authenticated using (true);
create policy read on khazzan.service_zones for select to authenticated using (active or (select khazzan_private.is_admin()));
create policy read on khazzan.tank_size_bands for select to authenticated using (true);

create policy read on khazzan.properties for select to authenticated
  using ((owner_id = (select auth.uid()) and (select khazzan_private.is_active())) or (select khazzan_private.is_admin()));
create policy add on khazzan.properties for insert to authenticated
  with check (owner_id = (select auth.uid()) and (select khazzan_private.is_active())
              and (select khazzan_private.has_service_consent()));
create policy edit on khazzan.properties for update to authenticated
  using (owner_id = (select auth.uid()) and archived_at is null and (select khazzan_private.is_active()))
  with check (owner_id = (select auth.uid()));

create policy read on khazzan.tanks for select to authenticated
  using ((khazzan_private.owns_property(property_id) and (select khazzan_private.is_active())) or (select khazzan_private.is_admin()));
create policy add on khazzan.tanks for insert to authenticated
  with check (khazzan_private.owns_property(property_id) and (select khazzan_private.is_active())
              and (select khazzan_private.has_service_consent()));
create policy edit on khazzan.tanks for update to authenticated
  using (khazzan_private.owns_property(property_id) and archived_at is null and (select khazzan_private.is_active()))
  with check (khazzan_private.owns_property(property_id));

create policy read on khazzan.waiting_list for select to authenticated
  using (user_id = (select auth.uid()) or (select khazzan_private.is_admin()));
create policy add on khazzan.waiting_list for insert to authenticated
  with check (user_id = (select auth.uid()) and (select khazzan_private.is_active())
              and (select khazzan_private.has_service_consent()));
create policy edit on khazzan.waiting_list for update to authenticated
  using (user_id = (select auth.uid()) and (select khazzan_private.is_active())) with check (user_id = (select auth.uid()));

create policy read on khazzan.data_requests for select to authenticated
  using (user_id = (select auth.uid()) or (select khazzan_private.is_admin()));
create policy add on khazzan.data_requests for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy read on khazzan.audit_log for select to authenticated using ((select khazzan_private.is_admin()));

-- The API signs in as this role and then switches to `authenticated` for each
-- request, so the rules above always apply. Set its password outside git.
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'khazzan_api') then
    create role khazzan_api nologin noinherit;
  end if;
end $$;
grant authenticated to khazzan_api;
grant usage on schema khazzan_private to khazzan_api;
grant execute on function khazzan_private.otp_allow(text, text) to khazzan_api;

-- ---------------------------------------------------- reference data

insert into khazzan.regions values (1, 'المنطقة الشرقية', 'Eastern Province');
insert into khazzan.cities values
  (1, 1, 'الدمام', 'Dammam'), (2, 1, 'الخبر', 'Khobar'), (3, 1, 'الظهران', 'Dhahran');
-- Proposed bands from the requirements, to check against local quotations.
insert into khazzan.tank_size_bands values
  ('rooftop', 'small', 1, 2500), ('rooftop', 'medium', 2501, 5000), ('rooftop', 'large', 5001, null),
  ('ground', 'small', 1, 5000), ('ground', 'medium', 5001, 15000), ('ground', 'large', 15001, null);
