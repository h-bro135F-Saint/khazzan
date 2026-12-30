-- Anyone can report a tank problem without signing in or saving a tank first.
-- The report itself then says who, where and which tank. Nothing that exists
-- changes, so the version online keeps working. Only touches the khazzan schemas.

alter table khazzan.service_requests
  alter column user_id drop not null,
  alter column property_id drop not null,
  add column contact_email text check (char_length(contact_email) between 3 and 254),
  add column city text check (city in ('dammam', 'khobar', 'dhahran', 'other')),
  add column district text check (char_length(district) between 1 and 120),
  add column requester text check (requester in ('owner', 'tenant', 'manager')),
  add column tank_type khazzan.tank_type,
  add column size_band khazzan.size_band,
  add column material khazzan.tank_material,
  add column privacy_version text check (char_length(privacy_version) between 1 and 40),
  add constraint open_report_is_complete check (
    (user_id is not null and property_id is not null)
    or (kind = 'problem' and num_nulls(contact_name, contact_phone, city, district, address, tank_type, size_band, privacy_version) = 0));

-- Network addresses are kept only as a hash, for one day.
create table khazzan_private.report_attempts (
  ip_hash text not null,
  at timestamptz not null default now()
);
create index report_attempts_lookup on khazzan_private.report_attempts (ip_hash, at);
alter table khazzan_private.report_attempts enable row level security;

-- 60 photos per customer, and 200 in all from people who are not signed in.
create or replace function khazzan_private.limit_photos() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (select user_id from khazzan.service_requests where id = new.request_id);
begin
  perform pg_advisory_xact_lock(hashtextextended('photos' || coalesce(v_user::text, ''), 0));
  if (select count(*) from khazzan.request_photos p
      join khazzan.service_requests r on r.id = p.request_id where r.user_id is not distinct from v_user)
      >= (case when v_user is null then 200 else 60 end) then
    raise exception 'too_many_photos' using errcode = 'KZ007';
  end if;
  return new;
end $$;

-- The only way in without signing in. It writes one report and returns its number, nothing else.
-- p_user comes from a checked sign-in, or is null. Limits: 10 reports an hour from one network
-- address, and 300 a day in all from people who are not signed in.
create function khazzan_private.send_report(p_ip text, p_user uuid, p_tank uuid, p jsonb, p_photos bytea[])
returns table (id uuid, request_number text)
language plpgsql security definer set search_path = '' as $$
declare
  v_ip text := encode(sha256(convert_to(p_ip, 'UTF8')), 'hex');
  v_property uuid;
  v_id uuid;
  v_number text;
begin
  perform pg_advisory_xact_lock(hashtextextended('khazzan-reports', 0));
  delete from khazzan_private.report_attempts a where a.at < now() - interval '1 day';
  if (select count(*) from khazzan_private.report_attempts a where a.ip_hash = v_ip and a.at > now() - interval '1 hour') >= 10
     or (p_user is null and (select count(*) from khazzan.service_requests r
                             where r.user_id is null and r.created_at > now() - interval '1 day') >= 300) then
    raise exception 'too_many_attempts' using errcode = 'KZ008';
  end if;
  insert into khazzan_private.report_attempts (ip_hash) values (v_ip);

  if p_user is not null and not exists (select 1 from khazzan.users u where u.id = p_user and u.status = 'active') then
    raise exception 'account_inactive' using errcode = 'KZ009';
  end if;
  if p_tank is not null then
    select t.property_id into v_property from khazzan.tanks t join khazzan.properties o on o.id = t.property_id
    where t.id = p_tank and o.owner_id = p_user and t.archived_at is null;
    if v_property is null then
      raise exception 'not_found' using errcode = 'KZ010';
    end if;
  end if;

  insert into khazzan.service_requests as r (user_id, property_id, kind, problem, note, contact_name, contact_phone, contact_email,
    city, district, address, requester, tank_type, size_band, material, privacy_version)
  values (p_user, v_property, 'problem', (p ->> 'problem')::khazzan.tank_problem, p ->> 'note', p ->> 'contact_name',
    p ->> 'contact_phone', p ->> 'contact_email', p ->> 'city', p ->> 'district', p ->> 'address', p ->> 'requester',
    (p ->> 'tank_type')::khazzan.tank_type, (p ->> 'size_band')::khazzan.size_band, (p ->> 'material')::khazzan.tank_material,
    p ->> 'privacy_version')
  returning r.id, r.request_number into v_id, v_number;
  if p_tank is not null then
    insert into khazzan.service_request_tanks (request_id, tank_id) values (v_id, p_tank);
  end if;
  insert into khazzan.request_photos (request_id, position, image)
  select v_id, n, image from unnest(p_photos) with ordinality as f (image, n);
  return query select v_id, v_number;
end $$;

revoke execute on function khazzan_private.send_report(text, uuid, uuid, jsonb, bytea[]) from public;
grant execute on function khazzan_private.send_report(text, uuid, uuid, jsonb, bytea[]) to khazzan_api;
