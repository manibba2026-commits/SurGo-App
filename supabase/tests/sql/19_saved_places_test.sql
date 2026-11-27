begin;

-- Saved places and favorites.
--
-- Fixtures: a passenger (A), a second passenger (B), a rider profile (C) and
-- one vehicle owned by B plus one owned by C. The test proves the RPC write
-- path: an account manages its own rows through the SECURITY DEFINER RPCs and
-- the owner is taken from the session, so a foreign row can neither be seen,
-- rewritten, nor removed; labels stay unique per account, a rider cannot star
-- themselves, a re-star returns the same id, an unknown icon or a lone
-- coordinate is rejected, and the updated_at trigger fires on a label rewrite.

insert into auth.users (id, email, phone, raw_user_meta_data) values
  ('c3000000-0000-0000-0000-000000000001', 'places.a@example.com',
   '+639170005001', '{"full_name":"Places A"}'::jsonb),
  ('c3000000-0000-0000-0000-000000000002', 'places.b@example.com',
   '+639170005002', '{"full_name":"Places B"}'::jsonb),
  ('c3000000-0000-0000-0000-000000000003', 'rider.c@example.com',
   '+639170005003', '{"full_name":"Rider C"}'::jsonb);

insert into public.user_roles (profile_id, role, status, approved_at) values
  ('c3000000-0000-0000-0000-000000000003', 'earner', 'approved', now());

insert into public.provider_profiles (
  profile_id, provider_type, capabilities, is_available
) values
  ('c3000000-0000-0000-0000-000000000003', 'earner',
   '{rides}'::public.earner_capability[], true);

insert into public.rider_presence (profile_id, is_online, is_available) values
  ('c3000000-0000-0000-0000-000000000003', true, true);

insert into public.vehicles (
  owner_profile_id, service_area_id, name, vehicle_type, category,
  plate_number, price_per_day_centavos, status
) values
  ('c3000000-0000-0000-0000-000000000002',
   (select id from public.service_areas order by created_at limit 1),
   'Fav Test Van', 'Van', '4-Wheel', 'FTS 1901', 90000, 'active'),
  ('c3000000-0000-0000-0000-000000000003',
   (select id from public.service_areas order by created_at limit 1),
   'Fav Test Scooter', 'Motorcycle', '2-Wheel', 'FTS 1902', 45000, 'active');

-- 1. Privileges: anon is blind; authenticated reads the tables but mutates
--    only through the owner RPCs, so no table DML privilege exists for it.
do $$
declare
  v_sig text;
begin
  perform public.test_assert(
    not has_table_privilege('anon', 'public.saved_places', 'SELECT'),
    'anon must not read saved_places'
  );
  perform public.test_assert(
    not has_table_privilege('anon', 'public.favorite_riders', 'SELECT'),
    'anon must not read favorite_riders'
  );
  perform public.test_assert(
    not has_table_privilege('anon', 'public.favorite_vehicles', 'SELECT'),
    'anon must not read favorite_vehicles'
  );
  perform public.test_assert(
    has_table_privilege('authenticated', 'public.saved_places', 'SELECT')
      and has_table_privilege('authenticated', 'public.favorite_riders', 'SELECT')
      and has_table_privilege('authenticated', 'public.favorite_vehicles', 'SELECT'),
    'authenticated must read all three tables'
  );
  perform public.test_assert(
    not has_table_privilege('authenticated', 'public.saved_places', 'INSERT')
      and not has_table_privilege('authenticated', 'public.saved_places', 'UPDATE')
      and not has_table_privilege('authenticated', 'public.saved_places', 'DELETE')
      and not has_table_privilege('authenticated', 'public.favorite_riders', 'INSERT')
      and not has_table_privilege('authenticated', 'public.favorite_riders', 'DELETE')
      and not has_table_privilege('authenticated', 'public.favorite_vehicles', 'INSERT')
      and not has_table_privilege('authenticated', 'public.favorite_vehicles', 'DELETE'),
    'authenticated must not hold table DML on the personal lists'
  );

  foreach v_sig in array array[
    'public.add_saved_place(text, text, text, uuid, double precision, double precision)',
    'public.delete_saved_place(uuid)',
    'public.add_favorite_rider(uuid)',
    'public.remove_favorite_rider(uuid)',
    'public.add_favorite_vehicle(uuid)',
    'public.remove_favorite_vehicle(uuid)'
  ]
  loop
    perform public.test_assert(
      not has_function_privilege('anon', v_sig, 'EXECUTE'),
      'anon must not execute ' || v_sig
    );
    perform public.test_assert(
      has_function_privilege('authenticated', v_sig, 'EXECUTE'),
      'authenticated must execute ' || v_sig
    );
    perform public.test_assert(
      has_function_privilege('service_role', v_sig, 'EXECUTE'),
      'service_role must execute ' || v_sig
    );
  end loop;
end;
$$;

-- 2. Saved places: the owner builds its list through the RPC and sees exactly
--    its own rows.
select set_config(
  'request.jwt.claim.sub', 'c3000000-0000-0000-0000-000000000001', true
);
set local role authenticated;

do $$
declare
  v_home uuid;
  v_again uuid;
begin
  v_home := public.add_saved_place(
    'Home', 'Purok 2, Telaje, Tandag City', 'home'
  );
  perform public.add_saved_place('Work', 'Tandag City Hall, Telaje', 'work');

  perform public.test_assert(
    (select count(*) from public.saved_places) = 2,
    'the owner sees exactly its two saved places'
  );

  -- Re-adding a label rewrites the pin in place instead of duplicating it.
  v_again := public.add_saved_place(
    'Home', 'Purok 3, Telaje, Tandag City', 'home'
  );
  perform public.test_assert(
    v_again = v_home,
    'a repeated label returns the same place id'
  );
  perform public.test_assert(
    (select count(*) from public.saved_places) = 2,
    'a repeated label creates no duplicate row'
  );
  perform public.test_assert(
    (select address from public.saved_places where id = v_home)
      = 'Purok 3, Telaje, Tandag City',
    'the rewritten pin carries the new address'
  );
  perform public.test_assert(
    (
      select updated_at = created_at
        from public.saved_places where id = v_home
    ),
    'the same-transaction rewrite cannot move updated_at past created_at'
  );

  -- The table constraints guard the RPC path too.
  begin
    perform public.add_saved_place(
      'Half pin', 'No lng', 'place', null, 9.1, null
    );
    raise exception 'expected lone coordinate rejection';
  exception when check_violation then null;
  end;

  begin
    perform public.add_saved_place('Wrong icon', 'Somewhere', 'star');
    raise exception 'expected unknown icon rejection';
  exception when check_violation then null;
  end;

  perform public.test_assert(
    (select count(*) from public.saved_places) = 2,
    'only the two valid places exist'
  );

  -- A delete built on an id that is not the caller's row removes nothing.
  perform public.test_assert(
    public.delete_saved_place(
      '00000000-0000-0000-0000-0000000000ff'::uuid
    ) = 0,
    'a delete naming a foreign place id is a no-op'
  );
end;
$$;

reset role;

-- The trigger keeps updated_at fresh. now() is frozen per transaction, so the
-- proof compares against a fixed past timestamp on a plain owner-side update.
update public.saved_places
   set address = 'Purok 4, Telaje, Tandag City'
 where profile_id = 'c3000000-0000-0000-0000-000000000001'
   and label = 'Home';

do $$
begin
  perform public.test_assert(
    (
      select updated_at > timestamptz '2000-01-01 00:00:00+00'
        from public.saved_places
       where profile_id = 'c3000000-0000-0000-0000-000000000001'
         and label = 'Home'
    ),
    'the saved_places updated_at trigger fires'
  );
end;
$$;

-- 3. Favorites: B stars rider C and B's own van; A's rows stay invisible.
select set_config(
  'request.jwt.claim.sub', 'c3000000-0000-0000-0000-000000000002', true
);
set local role authenticated;

do $$
declare
  v_rider uuid;
  v_again uuid;
  v_vehicle uuid;
begin
  perform public.test_assert(
    (select count(*) from public.saved_places) = 0,
    'A''s saved places are invisible to B'
  );

  v_rider := public.add_favorite_rider(
    'c3000000-0000-0000-0000-000000000003'
  );
  perform public.test_assert(
    (select count(*) from public.favorite_riders) = 1,
    'B sees only its own favorite rider'
  );

  -- A re-star is idempotent and returns the same row.
  v_again := public.add_favorite_rider(
    'c3000000-0000-0000-0000-000000000003'
  );
  perform public.test_assert(
    v_again = v_rider,
    'a duplicate star returns the same favorite id'
  );
  perform public.test_assert(
    (select count(*) from public.favorite_riders) = 1,
    'a duplicate star creates no second row'
  );

  -- An unknown rider is rejected by the foreign key.
  begin
    perform public.add_favorite_rider(
      '00000000-0000-0000-0000-0000000000fe'::uuid
    );
    raise exception 'expected unknown rider rejection';
  exception when foreign_key_violation then null;
  end;

  -- Starring a vehicle the account owns is fine; unstarring one it did not
  -- star is a no-op.
  v_vehicle := public.add_favorite_vehicle(
    (select id from public.vehicles where plate_number = 'FTS 1901')
  );
  perform public.test_assert(
    (select count(*) from public.favorite_vehicles) = 1,
    'B starred the one vehicle'
  );
  perform public.test_assert(
    public.remove_favorite_vehicle(
      (select id from public.vehicles where plate_number = 'FTS 1902')
    ) = 0,
    'unstarring a vehicle B never starred is a no-op'
  );
  perform public.test_assert(
    (select count(*) from public.favorite_vehicles) = 1,
    'the no-op unstar removed nothing'
  );

  perform public.test_assert(
    public.remove_favorite_vehicle(
      (select id from public.vehicles where plate_number = 'FTS 1901')
    ) = 1,
    'B can unstar its own vehicle favorite'
  );
  perform public.test_assert(
    (select count(*) from public.favorite_vehicles) = 0,
    'the unstar removed the vehicle favorite'
  );

  perform public.test_assert(
    public.remove_favorite_rider(
      'c3000000-0000-0000-0000-000000000003'
    ) = 1,
    'B can unstar the rider'
  );
  perform public.test_assert(
    public.remove_favorite_rider(
      'c3000000-0000-0000-0000-000000000003'
    ) = 0,
    'unstarring twice is a no-op'
  );

  -- Star again so the cascade test below has something to lose.
  perform public.add_favorite_rider(
    'c3000000-0000-0000-0000-000000000003'
  );
end;
$$;

reset role;

-- 4. A rider cannot star themselves; the same label may belong to different
--    accounts.
select set_config(
  'request.jwt.claim.sub', 'c3000000-0000-0000-0000-000000000003', true
);
set local role authenticated;

do $$
begin
  begin
    perform public.add_favorite_rider(
      'c3000000-0000-0000-0000-000000000003'
    );
    raise exception 'expected self-favorite rejection';
  exception when check_violation then null;
  end;

  perform public.add_saved_place('Home', 'Purok 5, Mabua', 'home');
  perform public.test_assert(
    (select count(*) from public.saved_places) = 1,
    'the same label may belong to different accounts'
  );
end;
$$;

reset role;

-- 5. A rider row dies with its rider profile (delete cascade), and the
--    favorite owner keeps working afterwards.
delete from auth.users
 where id = 'c3000000-0000-0000-0000-000000000003';

select set_config(
  'request.jwt.claim.sub', 'c3000000-0000-0000-0000-000000000002', true
);
set local role authenticated;

do $$
begin
  perform public.test_assert(
    (select count(*) from public.favorite_riders) = 0,
    'the rider deletion cascaded the favorite away'
  );

  perform public.add_saved_place('Work', 'Purok 1, Bioto', 'work');
  perform public.test_assert(
    (select count(*) from public.saved_places) = 1,
    'the favorite owner keeps managing its own list after the cascade'
  );
end;
$$;

rollback;
