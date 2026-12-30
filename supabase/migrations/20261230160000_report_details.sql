-- A problem report also says who to contact, the address in words, and shows photos.
-- Every new column may be empty, so the older website and phone app keep working.
-- Only adds to the khazzan schemas. Run it after 20261230150000_team_access.sql.

alter table khazzan.service_requests
  add column contact_name text check (char_length(contact_name) between 1 and 100),
  add column contact_phone text check (contact_phone ~ '^\+9665[0-9]{8}$'),
  add column address text check (char_length(address) between 1 and 200);

grant insert (contact_name, contact_phone, address) on khazzan.service_requests to authenticated;

-- The phone or browser makes photos small before sending them. JPEG only.
create table khazzan.request_photos (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references khazzan.service_requests (id) on delete cascade,
  position smallint not null check (position between 1 and 3),
  image bytea not null check (octet_length(image) <= 700000 and substring(image from 1 for 3) = '\xffd8ff'::bytea),
  created_at timestamptz not null default now(),
  unique (request_id, position)
);

create function khazzan_private.can_add_request_photo(p_request uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from khazzan.service_requests r
    where r.id = p_request and r.user_id = (select auth.uid()) and r.status = 'new');
$$;

-- 60 photos per customer, so one account can't fill the database.
create function khazzan_private.limit_photos() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (select user_id from khazzan.service_requests where id = new.request_id);
begin
  perform pg_advisory_xact_lock(hashtextextended('photos' || v_user, 0));
  if (select count(*) from khazzan.request_photos p
      join khazzan.service_requests r on r.id = p.request_id where r.user_id = v_user) >= 60 then
    raise exception 'too_many_photos' using errcode = 'KZ007';
  end if;
  return new;
end $$;
create trigger limit_photos before insert on khazzan.request_photos
  for each row execute function khazzan_private.limit_photos();

alter table khazzan.request_photos enable row level security;
revoke execute on function khazzan_private.can_add_request_photo(uuid), khazzan_private.limit_photos() from public;
grant execute on function khazzan_private.can_add_request_photo(uuid) to authenticated;
grant select on khazzan.request_photos to authenticated;
grant insert (request_id, position, image) on khazzan.request_photos to authenticated;

-- Follows the rules on service_requests, for customers and for the team.
create policy read on khazzan.request_photos for select to authenticated
  using (exists (select 1 from khazzan.service_requests r where r.id = request_id));
create policy add on khazzan.request_photos for insert to authenticated
  with check (khazzan_private.can_add_request_photo(request_id));
