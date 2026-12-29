-- The account behind a sample number, for the online test version. The API calls
-- it only when TEST_SIGN_IN is on, and this list is the only place it can sign in to.
create function khazzan_private.test_user(p_phone text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  if p_phone not in ('+966500000001', '+966500000002') then
    return null;
  end if;
  insert into khazzan.users (phone) values (p_phone) on conflict (phone) do nothing;
  select id into v_id from khazzan.users where phone = p_phone and role = 'customer';
  return v_id;
end $$;
revoke execute on function khazzan_private.test_user(text) from public;
grant execute on function khazzan_private.test_user(text) to khazzan_api;
