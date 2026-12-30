-- Anyone can ask for a cleaning without signing in, the way they can report a problem.
-- Reports, saved tanks and the version online keep working. Only touches the khazzan schemas.
-- Run it after 20261230180000_open_reports.sql.

alter table khazzan.service_requests
  -- Set when a cleaning without saved tanks is for both tanks: size_band is then the roof tank's.
  add column ground_size_band khazzan.size_band,
  add constraint ground_size_with_roof check (ground_size_band is null or (kind = 'cleaning' and tank_type = 'rooftop')),
  drop constraint open_report_is_complete,
  add constraint open_request_is_complete check (
    (user_id is not null and property_id is not null)
    or num_nulls(contact_name, contact_phone, city, district, address, tank_type, size_band, privacy_version) = 0);

-- The same function and the same limits, shared by reports and cleanings: 10 an hour from one
-- network address, and 300 a day in all from people who are not signed in.
create or replace function khazzan_private.send_report(p_ip text, p_user uuid, p_tank uuid, p jsonb, p_photos bytea[])
returns table (id uuid, request_number text)
language plpgsql security definer set search_path = '' as $$
declare
  v_ip text := encode(sha256(convert_to(p_ip, 'UTF8')), 'hex');
  v_property uuid;
  v_id uuid;
  v_number text;
  -- The version online before this one never says the kind.
  v_kind khazzan.request_kind := coalesce(p ->> 'kind', 'problem');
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
    city, district, address, requester, tank_type, size_band, material, privacy_version,
    preferred_on, time_of_day, disinfection, ground_size_band)
  values (p_user, v_property, v_kind, (p ->> 'problem')::khazzan.tank_problem, p ->> 'note', p ->> 'contact_name',
    p ->> 'contact_phone', p ->> 'contact_email', p ->> 'city', p ->> 'district', p ->> 'address', p ->> 'requester',
    (p ->> 'tank_type')::khazzan.tank_type, (p ->> 'size_band')::khazzan.size_band, (p ->> 'material')::khazzan.tank_material,
    p ->> 'privacy_version', (p ->> 'preferred_on')::date, (p ->> 'time_of_day')::khazzan.time_of_day,
    coalesce((p ->> 'disinfection')::boolean, false), (p ->> 'ground_size_band')::khazzan.size_band)
  returning r.id, r.request_number into v_id, v_number;
  if p_tank is not null then
    insert into khazzan.service_request_tanks (request_id, tank_id) values (v_id, p_tank);
  end if;
  insert into khazzan.request_photos (request_id, position, image)
  select v_id, n, image from unnest(p_photos) with ordinality as f (image, n);
  return query select v_id, v_number;
end $$;
