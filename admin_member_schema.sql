-- Mil Manager: Admin / Member role-based access
-- Project: mzrsljyppelrcnwkemex
-- Use this in a fresh Supabase project. In the existing project this schema is already applied.

create schema if not exists private;

-- Shared monthly state is stored outside the exposed API schema.
create table if not exists private.meal_app_state (
  singleton boolean primary key default true check (singleton = true),
  payload jsonb not null default '{"months":[],"transactions":[]}'::jsonb,
  updated_at timestamptz not null default now(),
  constraint meal_app_state_payload_object check (jsonb_typeof(payload) = 'object')
);

alter table private.meal_app_state enable row level security;
revoke all on table private.meal_app_state from public, anon, authenticated;

-- Each login gets exactly one role and (for members) a name that maps to the spreadsheet member name.
create table if not exists public.meal_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text unique,
  member_name text not null default '',
  role text not null default 'pending'
    check (role in ('pending','admin','member')),
  created_at timestamptz not null default now()
);

alter table public.meal_profiles enable row level security;
revoke all on public.meal_profiles from public, anon;
grant select on public.meal_profiles to authenticated;

create unique index if not exists meal_profiles_unique_member_name
on public.meal_profiles (lower(btrim(member_name)))
where role = 'member';

-- Internal helper for the profile SELECT policy; private schema is not an exposed API schema.
create or replace function private.is_meal_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.meal_profiles p
    where p.user_id = (select auth.uid())
      and p.role = 'admin'
  );
$function$;

revoke all on function private.is_meal_admin() from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.is_meal_admin() to authenticated;

drop policy if exists meal_profiles_read_self_or_admin on public.meal_profiles;
create policy meal_profiles_read_self_or_admin
on public.meal_profiles
for select
to authenticated
using (
  user_id = (select auth.uid())
  or (select private.is_meal_admin())
);

-- Automatically create a pending profile on Auth signup.
create or replace function private.handle_new_meal_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.meal_profiles (user_id, email, member_name, role)
  values (
    new.id,
    new.email,
    coalesce(nullif(new.raw_user_meta_data ->> 'member_name', ''), split_part(coalesce(new.email,''), '@', 1)),
    'pending'
  )
  on conflict (user_id) do update
    set email = excluded.email;
  return new;
end;
$function$;

revoke all on function private.handle_new_meal_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created_meal_profile on auth.users;
create trigger on_auth_user_created_meal_profile
after insert on auth.users
for each row execute function private.handle_new_meal_user();

-- Only the first signed-up account can claim the initial Admin role.
create or replace function private.meal_claim_first_admin(p_admin_name text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_role text;
begin
  if v_uid is null then
    raise exception using errcode = '28000', message = 'Please sign in first';
  end if;
  if p_admin_name is null or length(trim(p_admin_name)) < 2 then
    raise exception using errcode = '22023', message = 'Admin name must contain at least 2 characters';
  end if;

  perform pg_advisory_xact_lock(831704219);

  select role into v_role
  from public.meal_profiles
  where user_id = v_uid
  for update;

  if v_role is null then
    raise exception using errcode = 'P0002', message = 'Profile not found';
  end if;
  if v_role = 'admin' then
    return jsonb_build_object('role', 'admin');
  end if;
  if exists (select 1 from public.meal_profiles where role = 'admin') then
    raise exception using errcode = '42501', message = 'An admin account already exists';
  end if;
  if v_role <> 'pending' then
    raise exception using errcode = '42501', message = 'This account cannot be promoted';
  end if;

  update public.meal_profiles
    set role = 'admin', member_name = trim(p_admin_name)
  where user_id = v_uid;

  return jsonb_build_object('role', 'admin');
end;
$function$;

-- Authenticated Admin sees the full state; a Member gets only their own meal/deposit row.
create or replace function private.meal_auth_get_data()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_member_name text;
  v_payload jsonb;
  v_updated timestamptz;
  v_month jsonb;
  v_days jsonb;
  v_months jsonb := '[]'::jsonb;
  v_transactions jsonb;
  v_index integer;
  v_all_meals numeric;
  v_all_deposits numeric;
  v_rate numeric;
begin
  if v_uid is null then
    raise exception using errcode = '28000', message = 'Please sign in first';
  end if;

  select role, member_name into v_role, v_member_name
  from public.meal_profiles
  where user_id = v_uid;

  if v_role not in ('admin','member') then
    raise exception using errcode = '42501', message = 'This account has not been approved';
  end if;

  select payload, updated_at into v_payload, v_updated
  from private.meal_app_state
  where singleton = true;

  if v_payload is null then
    return jsonb_build_object('payload', null, 'updated_at', v_updated, 'role', v_role, 'member_name', v_member_name);
  end if;

  if v_role = 'admin' then
    return jsonb_build_object('payload', v_payload, 'updated_at', v_updated, 'role', v_role, 'member_name', v_member_name);
  end if;

  for v_month in
    select value from jsonb_array_elements(coalesce(v_payload -> 'months', '[]'::jsonb))
  loop
    select (ordinality - 1)::integer into v_index
    from jsonb_array_elements_text(coalesce(v_month -> 'names', '[]'::jsonb))
         with ordinality as n(value, ordinality)
    where n.value = v_member_name
    limit 1;

    if v_index is not null then
      select coalesce(sum((x.value #>> '{}')::numeric), 0)
      into v_all_deposits
      from jsonb_array_elements(coalesce(v_month -> 'deposits', '[]'::jsonb)) as x(value);

      select coalesce(sum((x.value #>> '{}')::numeric), 0)
      into v_all_meals
      from jsonb_array_elements(coalesce(v_month -> 'days', '[]'::jsonb)) as d(value)
      cross join lateral jsonb_array_elements(coalesce(d.value -> 'meals', '[]'::jsonb)) as x(value);

      v_rate := case when v_all_meals > 0 then v_all_deposits / v_all_meals else 0 end;

      select coalesce(
        jsonb_agg(
          d.value || jsonb_build_object(
            'meals',
            jsonb_build_array(coalesce(d.value -> 'meals' -> v_index, '0'::jsonb))
          )
          order by d.ordinality
        ),
        '[]'::jsonb
      ) into v_days
      from jsonb_array_elements(coalesce(v_month -> 'days', '[]'::jsonb))
           with ordinality as d(value, ordinality);

      v_months := v_months || jsonb_build_array(
        (v_month - 'names' - 'days' - 'deposits') ||
        jsonb_build_object(
          'names', jsonb_build_array(v_member_name),
          'days', v_days,
          'deposits', jsonb_build_array(coalesce(v_month -> 'deposits' -> v_index, '0'::jsonb)),
          'global_meal_rate', v_rate,
          'global_total_meals', v_all_meals,
          'global_total_deposits', v_all_deposits
        )
      );
    end if;
    v_index := null;
  end loop;

  select coalesce(jsonb_agg(t.value order by t.ordinality desc), '[]'::jsonb)
  into v_transactions
  from jsonb_array_elements(coalesce(v_payload -> 'transactions', '[]'::jsonb))
       with ordinality as t(value, ordinality)
  where t.value ->> 'member' = v_member_name;

  return jsonb_build_object(
    'payload', jsonb_build_object('months', v_months, 'transactions', coalesce(v_transactions, '[]'::jsonb)),
    'updated_at', v_updated,
    'role', v_role,
    'member_name', v_member_name
  );
end;
$function$;

-- Only Admin can replace the shared monthly state.
create or replace function private.meal_auth_save_admin_data(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_updated timestamptz;
begin
  if v_uid is null then
    raise exception using errcode = '28000', message = 'Please sign in first';
  end if;

  if not exists (
    select 1 from public.meal_profiles
    where user_id = v_uid and role = 'admin'
  ) then
    raise exception using errcode = '42501', message = 'Admin access required';
  end if;

  if p_payload is null
     or jsonb_typeof(p_payload) <> 'object'
     or jsonb_typeof(p_payload -> 'months') <> 'array'
     or (p_payload ? 'transactions' and jsonb_typeof(p_payload -> 'transactions') <> 'array')
     or octet_length(p_payload::text) > 900000 then
    raise exception using errcode = '22023', message = 'Invalid or oversized meal manager data';
  end if;

  insert into private.meal_app_state (singleton, payload, updated_at)
  values (true, p_payload, now())
  on conflict (singleton) do update
    set payload = excluded.payload,
        updated_at = excluded.updated_at
  returning updated_at into v_updated;

  return jsonb_build_object('updated_at', v_updated);
end;
$function$;

-- Private-schema helper privileges; helpers cannot be called through the public REST RPC surface.
revoke all on function private.meal_claim_first_admin(text) from public, anon;
revoke all on function private.meal_auth_get_data() from public, anon;
revoke all on function private.meal_auth_save_admin_data(jsonb) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.meal_claim_first_admin(text) to authenticated;
grant execute on function private.meal_auth_get_data() to authenticated;
grant execute on function private.meal_auth_save_admin_data(jsonb) to authenticated;

-- Public Data API wrappers are SECURITY INVOKER; authorization runs in the private helpers.
create or replace function public.meal_claim_first_admin(p_admin_name text)
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select private.meal_claim_first_admin(p_admin_name);
$function$;

create or replace function public.meal_auth_get_data()
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select private.meal_auth_get_data();
$function$;

create or replace function public.meal_auth_save_admin_data(p_payload jsonb)
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select private.meal_auth_save_admin_data(p_payload);
$function$;

revoke all on function public.meal_claim_first_admin(text) from public, anon;
revoke all on function public.meal_auth_get_data() from public, anon;
revoke all on function public.meal_auth_save_admin_data(jsonb) from public, anon;
grant execute on function public.meal_claim_first_admin(text) to authenticated;
grant execute on function public.meal_auth_get_data() to authenticated;
grant execute on function public.meal_auth_save_admin_data(jsonb) to authenticated;

-- Hide first-admin bootstrap after the first Admin exists.
create or replace function private.meal_admin_setup_open()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select not exists (
    select 1 from public.meal_profiles where role = 'admin'
  );
$function$;

revoke all on function private.meal_admin_setup_open() from public, authenticated;
grant usage on schema private to anon, authenticated;
grant execute on function private.meal_admin_setup_open() to anon, authenticated;

create or replace function public.meal_admin_setup_open()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select private.meal_admin_setup_open();
$function$;

revoke all on function public.meal_admin_setup_open() from public;
grant execute on function public.meal_admin_setup_open() to anon, authenticated;
