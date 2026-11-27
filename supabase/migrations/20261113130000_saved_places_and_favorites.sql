-- Saved places and favorites.
--
-- The Flutter app kept these three personal lists in device memory, seeded
-- from `assets/db/locations.json` and `assets/db/users.json`. They are now
-- database rows so every signed-in account gets the same lists on any device:
--
--   * saved_places       — the passenger's pinned locations (home, work, …)
--   * favorite_riders    — riders this account starred after a trip
--   * favorite_vehicles  — rental listings this account starred
--
-- Writes follow the schema-wide convention: clients hold SELECT on the tables
-- and mutate through SECURITY DEFINER RPCs that derive the owner from the
-- session (`auth.uid()`), never from a parameter. The RPCs stay thin — every
-- column is a value the owner supplies or a reference the owner chooses, and
-- none of the columns are audited money — so the table constraints remain the
-- single validation authority (labels, icons, paired coordinates, no
-- self-favorites, no duplicate stars). Display data (rider name, rating,
-- vehicle price, owner name) is NOT copied here — profiles, vehicles and
-- rider_presence stay the single source of truth, and the repository derives
-- what the UI shows.

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------

create table if not exists public.saved_places (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  label text not null,
  address text not null,
  icon text not null default 'place',
  barangay_id uuid references public.barangays(id) on delete set null,
  latitude double precision,
  longitude double precision,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint saved_places_icon_check
    check (icon in ('home', 'work', 'place')),
  constraint saved_places_label_check
    check (char_length(btrim(label)) between 1 and 60),
  constraint saved_places_address_check
    check (char_length(btrim(address)) between 1 and 240),
  constraint saved_places_latitude_check
    check (latitude is null or latitude between -90 and 90),
  constraint saved_places_longitude_check
    check (longitude is null or longitude between -180 and 180),
  constraint saved_places_coordinates_pair_check
    check (
      (latitude is null and longitude is null)
      or (latitude is not null and longitude is not null)
    ),
  constraint saved_places_profile_label_key unique (profile_id, label)
);

create table if not exists public.favorite_riders (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  rider_profile_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint favorite_riders_not_self_check
    check (rider_profile_id <> profile_id),
  constraint favorite_riders_pair_key unique (profile_id, rider_profile_id)
);

create table if not exists public.favorite_vehicles (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  vehicle_id uuid not null references public.vehicles(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint favorite_vehicles_pair_key unique (profile_id, vehicle_id)
);

create index if not exists saved_places_profile_idx
  on public.saved_places (profile_id, created_at);
create index if not exists favorite_riders_profile_idx
  on public.favorite_riders (profile_id, created_at);
create index if not exists favorite_vehicles_profile_idx
  on public.favorite_vehicles (profile_id, created_at);

comment on table public.saved_places is
  'Per-account pinned locations. Owner-only via RLS and the saved-place RPCs.';
comment on table public.favorite_riders is
  'Per-account starred riders. References profiles; no copied display data.';
comment on table public.favorite_vehicles is
  'Per-account starred rental listings. References vehicles.';

-- ---------------------------------------------------------------------------
-- 2. updated_at triggers (same helper as every other table)
-- ---------------------------------------------------------------------------

drop trigger if exists saved_places_set_updated_at on public.saved_places;
create trigger saved_places_set_updated_at
  before update on public.saved_places
  for each row execute function public.set_updated_at();

drop trigger if exists favorite_riders_set_updated_at on public.favorite_riders;
create trigger favorite_riders_set_updated_at
  before update on public.favorite_riders
  for each row execute function public.set_updated_at();

drop trigger if exists favorite_vehicles_set_updated_at
  on public.favorite_vehicles;
create trigger favorite_vehicles_set_updated_at
  before update on public.favorite_vehicles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 3. Row level security — owner-only, all four statements
--
-- The RPCs run as the owner and already scope every statement to the caller,
-- so these policies are defense in depth: if table DML is ever granted to a
-- client role, the rows are still confined to their owner. The favorites
-- tables have no UPDATE policy — a star is inserted or deleted, never edited.
-- ---------------------------------------------------------------------------

alter table public.saved_places enable row level security;
alter table public.favorite_riders enable row level security;
alter table public.favorite_vehicles enable row level security;

drop policy if exists "saved places read own" on public.saved_places;
create policy "saved places read own"
  on public.saved_places for select to authenticated
  using (profile_id = auth.uid());

drop policy if exists "saved places insert own" on public.saved_places;
create policy "saved places insert own"
  on public.saved_places for insert to authenticated
  with check (profile_id = auth.uid());

drop policy if exists "saved places update own" on public.saved_places;
create policy "saved places update own"
  on public.saved_places for update to authenticated
  using (profile_id = auth.uid())
  with check (profile_id = auth.uid());

drop policy if exists "saved places delete own" on public.saved_places;
create policy "saved places delete own"
  on public.saved_places for delete to authenticated
  using (profile_id = auth.uid());

drop policy if exists "favorite riders read own" on public.favorite_riders;
create policy "favorite riders read own"
  on public.favorite_riders for select to authenticated
  using (profile_id = auth.uid());

drop policy if exists "favorite riders insert own" on public.favorite_riders;
create policy "favorite riders insert own"
  on public.favorite_riders for insert to authenticated
  with check (profile_id = auth.uid());

drop policy if exists "favorite riders delete own" on public.favorite_riders;
create policy "favorite riders delete own"
  on public.favorite_riders for delete to authenticated
  using (profile_id = auth.uid());

drop policy if exists "favorite vehicles read own" on public.favorite_vehicles;
create policy "favorite vehicles read own"
  on public.favorite_vehicles for select to authenticated
  using (profile_id = auth.uid());

drop policy if exists "favorite vehicles insert own"
  on public.favorite_vehicles;
create policy "favorite vehicles insert own"
  on public.favorite_vehicles for insert to authenticated
  with check (profile_id = auth.uid());

drop policy if exists "favorite vehicles delete own"
  on public.favorite_vehicles;
create policy "favorite vehicles delete own"
  on public.favorite_vehicles for delete to authenticated
  using (profile_id = auth.uid());

-- ---------------------------------------------------------------------------
-- 4. Owner RPCs
-- ---------------------------------------------------------------------------

create or replace function public.add_saved_place(
  p_label text,
  p_address text,
  p_icon text default 'place',
  p_barangay_id uuid default null,
  p_latitude double precision default null,
  p_longitude double precision default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_place_id uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Sign in to save places.' using errcode = '42501';
  end if;

  -- Re-adding a label rewrites that pin in place instead of duplicating it,
  -- so a stale address never lingers behind a new one.
  insert into public.saved_places
    (profile_id, label, address, icon, barangay_id, latitude, longitude)
  values
    (v_uid, p_label, p_address, p_icon,
     p_barangay_id, p_latitude, p_longitude)
  on conflict (profile_id, label) do update
    set address = excluded.address,
        icon = excluded.icon,
        barangay_id = excluded.barangay_id,
        latitude = excluded.latitude,
        longitude = excluded.longitude
  returning id into v_place_id;
  return v_place_id;
end;
$$;

create or replace function public.delete_saved_place(
  p_place_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in to remove saved places.' using errcode = '42501';
  end if;

  -- The owner predicate is the authorization check: a place id from another
  -- account matches no row, so the caller cannot probe or remove it.
  delete from public.saved_places
   where id = p_place_id
     and profile_id = auth.uid();
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.add_favorite_rider(
  p_rider_profile_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_row_id uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Sign in to star riders.' using errcode = '42501';
  end if;

  -- Starring yourself is rejected by the not-self check; a duplicate star
  -- falls through to the idempotent select below and returns the same id.
  insert into public.favorite_riders (profile_id, rider_profile_id)
  values (v_uid, p_rider_profile_id)
  on conflict (profile_id, rider_profile_id) do nothing
  returning id into v_row_id;

  if v_row_id is null then
    select id into v_row_id
      from public.favorite_riders
     where profile_id = v_uid
       and rider_profile_id = p_rider_profile_id;
  end if;
  return v_row_id;
end;
$$;

create or replace function public.remove_favorite_rider(
  p_rider_profile_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in to unstar riders.' using errcode = '42501';
  end if;

  delete from public.favorite_riders
   where profile_id = auth.uid()
     and rider_profile_id = p_rider_profile_id;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.add_favorite_vehicle(
  p_vehicle_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_row_id uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Sign in to star vehicles.' using errcode = '42501';
  end if;

  -- A duplicate star falls through to the idempotent select below and
  -- returns the same id; an unknown vehicle is rejected by the foreign key.
  insert into public.favorite_vehicles (profile_id, vehicle_id)
  values (v_uid, p_vehicle_id)
  on conflict (profile_id, vehicle_id) do nothing
  returning id into v_row_id;

  if v_row_id is null then
    select id into v_row_id
      from public.favorite_vehicles
     where profile_id = v_uid
       and vehicle_id = p_vehicle_id;
  end if;
  return v_row_id;
end;
$$;

create or replace function public.remove_favorite_vehicle(
  p_vehicle_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in to unstar vehicles.' using errcode = '42501';
  end if;

  delete from public.favorite_vehicles
   where profile_id = auth.uid()
     and vehicle_id = p_vehicle_id;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Privileges
-- ---------------------------------------------------------------------------

-- The hardening migration's default privileges already give a new table
-- SELECT to authenticated and ALL to service_role; these statements make the
-- intent explicit and independent of the defaults. Table DML is deliberately
-- NOT granted to authenticated — the RPCs above are the only write path.
revoke all on public.saved_places from anon, authenticated;
revoke all on public.favorite_riders from anon, authenticated;
revoke all on public.favorite_vehicles from anon, authenticated;

grant select on public.saved_places to authenticated, service_role;
grant select on public.favorite_riders to authenticated, service_role;
grant select on public.favorite_vehicles to authenticated, service_role;

revoke all on function public.add_saved_place(
  text, text, text, uuid, double precision, double precision
) from public, anon, authenticated;
grant execute on function public.add_saved_place(
  text, text, text, uuid, double precision, double precision
) to authenticated, service_role;

revoke all on function public.delete_saved_place(uuid)
  from public, anon, authenticated;
grant execute on function public.delete_saved_place(uuid)
  to authenticated, service_role;

revoke all on function public.add_favorite_rider(uuid)
  from public, anon, authenticated;
grant execute on function public.add_favorite_rider(uuid)
  to authenticated, service_role;

revoke all on function public.remove_favorite_rider(uuid)
  from public, anon, authenticated;
grant execute on function public.remove_favorite_rider(uuid)
  to authenticated, service_role;

revoke all on function public.add_favorite_vehicle(uuid)
  from public, anon, authenticated;
grant execute on function public.add_favorite_vehicle(uuid)
  to authenticated, service_role;

revoke all on function public.remove_favorite_vehicle(uuid)
  from public, anon, authenticated;
grant execute on function public.remove_favorite_vehicle(uuid)
  to authenticated, service_role;
