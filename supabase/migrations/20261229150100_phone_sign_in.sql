-- Links Supabase Auth to Khazzan accounts. Skip this file while the database is
-- shared with another app: that app's sign-ups would become Khazzan accounts.
create function khazzan_private.on_auth_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and new.phone <> '' then
    insert into khazzan.users (id, phone) values (new.id, '+' || ltrim(new.phone, '+'))
    on conflict (id) do update set phone = excluded.phone;
  end if;
  return new;
end $$;
create trigger khazzan_on_auth_user after insert or update of phone on auth.users
  for each row execute function khazzan_private.on_auth_user();

revoke execute on function khazzan_private.on_auth_user() from public;
