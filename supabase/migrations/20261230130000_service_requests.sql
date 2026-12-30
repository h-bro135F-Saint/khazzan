-- Customers ask for a cleaning or report a problem with a tank. A request is
-- not a booking: prices, companies and payments come later. Only adds to the
-- khazzan schemas.

create type khazzan.request_kind as enum ('cleaning', 'problem');
create type khazzan.request_status as enum ('new', 'confirmed', 'done', 'cancelled');
create type khazzan.time_of_day as enum ('morning', 'afternoon', 'evening');
create type khazzan.tank_problem as enum ('leak', 'dirty', 'smell', 'cover', 'other');

create sequence khazzan.request_number_seq start 1001;

create table khazzan.service_requests (
  id uuid primary key default gen_random_uuid(),
  request_number text not null unique default ('KR-' || nextval('khazzan.request_number_seq')),
  user_id uuid not null references khazzan.users (id),
  property_id uuid not null references khazzan.properties (id),
  kind khazzan.request_kind not null,
  status khazzan.request_status not null default 'new',
  preferred_on date,
  time_of_day khazzan.time_of_day,
  disinfection boolean not null default false,
  problem khazzan.tank_problem,
  note text check (char_length(note) between 1 and 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (num_nonnulls(preferred_on, time_of_day) = case kind when 'cleaning' then 2 else 0 end),
  check ((problem is not null) = (kind = 'problem')),
  check (kind = 'cleaning' or not disinfection),
  check (problem is distinct from 'other' or note is not null)
);
create index service_requests_user on khazzan.service_requests (user_id, created_at desc);
create index service_requests_property on khazzan.service_requests (property_id);
create index service_requests_open on khazzan.service_requests (created_at) where status in ('new', 'confirmed');

create table khazzan.service_request_tanks (
  request_id uuid not null references khazzan.service_requests (id),
  tank_id uuid not null references khazzan.tanks (id),
  primary key (request_id, tank_id)
);
create index service_request_tanks_tank on khazzan.service_request_tanks (tank_id);

create function khazzan_private.check_request_date() returns trigger
language plpgsql set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  if new.preferred_on not between today + 1 and today + 90 then
    raise exception 'date_not_available' using errcode = 'KZ004';
  end if;
  return new;
end $$;

-- The request and the tank must both be the customer's, at the same property.
create function khazzan_private.can_add_request_tank(p_request uuid, p_tank uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from khazzan.service_requests r
    join khazzan.tanks t on t.property_id = r.property_id and t.archived_at is null
    where r.id = p_request and t.id = p_tank and r.user_id = (select auth.uid()) and r.status = 'new');
$$;

-- One open request of the same sort per tank. Locking the tank makes a double tap safe.
create function khazzan_private.no_repeat_request() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from khazzan.tanks where id = new.tank_id for update;
  if exists (
    select 1 from khazzan.service_requests mine
    join khazzan.service_requests r on r.kind = mine.kind and r.problem is not distinct from mine.problem
    join khazzan.service_request_tanks k on k.request_id = r.id
    where mine.id = new.request_id and r.id <> mine.id
      and k.tank_id = new.tank_id and r.status in ('new', 'confirmed')) then
    raise exception 'already_requested' using errcode = 'KZ005';
  end if;
  return new;
end $$;

-- A tank (or its property) can't be removed while someone is due to visit it.
create function khazzan_private.keep_requested_tank() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (
    select 1 from khazzan.service_request_tanks k
    join khazzan.service_requests r on r.id = k.request_id
    where k.tank_id = new.id and r.status in ('new', 'confirmed')) then
    raise exception 'open_request' using errcode = 'KZ006';
  end if;
  return new;
end $$;

create trigger check_date before insert or update of preferred_on on khazzan.service_requests
  for each row when (new.preferred_on is not null) execute function khazzan_private.check_request_date();
create trigger touch before update on khazzan.service_requests
  for each row execute function khazzan_private.touch();
create trigger audit after insert or update or delete on khazzan.service_requests
  for each row execute function khazzan_private.audit();
create trigger no_repeat before insert on khazzan.service_request_tanks
  for each row execute function khazzan_private.no_repeat_request();
create trigger keep_requested before update of archived_at on khazzan.tanks
  for each row when (old.archived_at is null and new.archived_at is not null)
  execute function khazzan_private.keep_requested_tank();

alter table khazzan.service_requests enable row level security;
alter table khazzan.service_request_tanks enable row level security;

revoke execute on function khazzan_private.check_request_date(), khazzan_private.can_add_request_tank(uuid, uuid),
  khazzan_private.no_repeat_request(), khazzan_private.keep_requested_tank() from public;
grant execute on function khazzan_private.can_add_request_tank(uuid, uuid) to authenticated;
grant usage on sequence khazzan.request_number_seq to authenticated;
grant select on khazzan.service_requests, khazzan.service_request_tanks to authenticated;
grant insert (user_id, property_id, kind, preferred_on, time_of_day, disinfection, problem, note)
  on khazzan.service_requests to authenticated;
grant update (status) on khazzan.service_requests to authenticated;
grant insert (request_id, tank_id) on khazzan.service_request_tanks to authenticated;

create policy read on khazzan.service_requests for select to authenticated
  using ((user_id = (select auth.uid()) and (select khazzan_private.is_active())) or (select khazzan_private.is_admin()));
create policy add on khazzan.service_requests for insert to authenticated
  with check (user_id = (select auth.uid()) and khazzan_private.owns_property(property_id)
              and (select khazzan_private.is_active()) and (select khazzan_private.has_service_consent()));
-- The only change a customer can make is to cancel an open request.
create policy cancel on khazzan.service_requests for update to authenticated
  using (user_id = (select auth.uid()) and status in ('new', 'confirmed') and (select khazzan_private.is_active()))
  with check (user_id = (select auth.uid()) and status = 'cancelled');

-- Follows the rules on service_requests.
create policy read on khazzan.service_request_tanks for select to authenticated
  using (exists (select 1 from khazzan.service_requests r where r.id = request_id));
create policy add on khazzan.service_request_tanks for insert to authenticated
  with check (khazzan_private.can_add_request_tank(request_id, tank_id));
