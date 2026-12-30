-- The Khazzan team signs in with a name and a password, apart from customers,
-- and can only read requests and move them along. Team accounts are not admins:
-- everything else still needs the admin role and a second sign-in factor.
-- Only adds to the khazzan schemas.

create table khazzan_private.team_accounts (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (name = lower(btrim(name)) and char_length(name) between 2 and 40),
  password_hash text,
  invite_hash text unique,
  invite_expires_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  check ((invite_hash is null) = (invite_expires_at is null))
);

-- Only a hash of the browser's token is kept, so a copy of this table opens nothing.
create table khazzan_private.team_sessions (
  token_hash text primary key,
  account_id uuid not null references khazzan_private.team_accounts (id) on delete cascade,
  expires_at timestamptz not null default now() + interval '12 hours'
);
create index team_sessions_account on khazzan_private.team_sessions (account_id);

create table khazzan_private.team_attempts (
  ip text not null,
  at timestamptz not null default now()
);
create index team_attempts_lookup on khazzan_private.team_attempts (ip, at);

alter table khazzan_private.team_accounts enable row level security;
alter table khazzan_private.team_sessions enable row level security;
alter table khazzan_private.team_attempts enable row level security;

-- Run by the owner in the SQL editor. Makes the account if needed and returns the
-- secret part of a link that works once, for 7 days: /team#invite=<text>
-- For an existing account the old password works until the link is used.
create function khazzan_private.team_invite(p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  insert into khazzan_private.team_accounts as a (name, invite_hash, invite_expires_at)
  values (lower(btrim(p_name)), encode(sha256(convert_to(token, 'UTF8')), 'hex'), now() + interval '7 days')
  on conflict (name) do update
    set invite_hash = excluded.invite_hash, invite_expires_at = excluded.invite_expires_at;
  return token;
end $$;

-- 10 tries per network address in 15 minutes.
create function khazzan_private.team_allow(p_ip text) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended('team' || p_ip, 0));
  delete from khazzan_private.team_attempts where at < now() - interval '1 day';
  if (select count(*) from khazzan_private.team_attempts
      where ip = p_ip and at > now() - interval '15 minutes') >= 10 then
    return false;
  end if;
  insert into khazzan_private.team_attempts (ip) values (p_ip);
  return true;
end $$;

create function khazzan_private.team_account(p_name text)
returns table (id uuid, password_hash text)
language sql stable security definer set search_path = '' as $$
  select a.id, a.password_hash from khazzan_private.team_accounts a
  where a.name = lower(btrim(p_name)) and a.active and a.password_hash is not null;
$$;

-- Uses up the link, sets the password and ends the account's other sessions.
create function khazzan_private.team_accept(p_invite_hash text, p_password_hash text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  update khazzan_private.team_accounts
  set password_hash = p_password_hash, invite_hash = null, invite_expires_at = null
  where invite_hash = p_invite_hash and invite_expires_at > now() and active
  returning id into v_id;
  delete from khazzan_private.team_sessions where account_id = v_id;
  return v_id;
end $$;

create function khazzan_private.team_start(p_account uuid, p_token_hash text) returns void
language sql security definer set search_path = '' as $$
  delete from khazzan_private.team_sessions where expires_at < now();
  insert into khazzan_private.team_sessions (token_hash, account_id) values (p_token_hash, p_account);
$$;

create function khazzan_private.team_session(p_token_hash text)
returns table (id uuid, name text)
language sql stable security definer set search_path = '' as $$
  select a.id, a.name from khazzan_private.team_sessions s
  join khazzan_private.team_accounts a on a.id = s.account_id
  where s.token_hash = p_token_hash and s.expires_at > now() and a.active;
$$;

create function khazzan_private.team_end(p_token_hash text) returns void
language sql security definer set search_path = '' as $$
  delete from khazzan_private.team_sessions where token_hash = p_token_hash;
$$;

create function khazzan_private.is_team() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from khazzan_private.team_accounts where id = (select auth.uid()) and active);
$$;

revoke execute on function khazzan_private.team_invite(text), khazzan_private.team_allow(text),
  khazzan_private.team_account(text), khazzan_private.team_accept(text, text), khazzan_private.team_start(uuid, text),
  khazzan_private.team_session(text), khazzan_private.team_end(text), khazzan_private.is_team() from public;
grant execute on function khazzan_private.team_allow(text), khazzan_private.team_account(text),
  khazzan_private.team_accept(text, text), khazzan_private.team_start(uuid, text), khazzan_private.team_session(text),
  khazzan_private.team_end(text) to khazzan_api;
grant execute on function khazzan_private.is_team() to authenticated;

-- The team sees requests, and only the customers, properties and tanks in them.
create policy team_read on khazzan.service_requests for select to authenticated
  using ((select khazzan_private.is_team()));
create policy team_read on khazzan.users for select to authenticated
  using ((select khazzan_private.is_team()) and exists (select 1 from khazzan.service_requests r where r.user_id = users.id));
create policy team_read on khazzan.properties for select to authenticated
  using ((select khazzan_private.is_team()) and exists (select 1 from khazzan.service_requests r where r.property_id = properties.id));
create policy team_read on khazzan.tanks for select to authenticated
  using ((select khazzan_private.is_team()) and exists (select 1 from khazzan.service_request_tanks k where k.tank_id = tanks.id));

-- A finished or cancelled request stays closed: the customer may already have sent a new one.
create policy team_move on khazzan.service_requests for update to authenticated
  using ((select khazzan_private.is_team()) and status in ('new', 'confirmed'))
  with check ((select khazzan_private.is_team()));
