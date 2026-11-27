-- Idempotent demo saved places and favorites for the hosted SurGo project.
--
-- Complements `demo-presence.sql` / `demo-activity.sql`: the personal lists the
-- Flutter app used to keep in device memory now live in `saved_places`,
-- `favorite_riders` and `favorite_vehicles` (migration
-- 20261113130000_saved_places_and_favorites).
--
-- Rules carried over from the other demo seeds:
--   * Every row is keyed to an existing profile by phone, so rerunning updates
--     the same rows and never creates an account or a second list.
--   * Deterministic UUIDs (md5('surgo:demo:<kind>:<key>')) keep re-runs stable.
--   * The suspended account (Junel Ramos) owns no seeded row — a suspended
--     identity cannot appear to be an active customer. He may still be the
--     *target* of a favorite (the demo Jr stars him, exactly like the offline
--     seed in assets/db/users.json did).
--   * Real (non-demo) accounts are left alone: they build their own lists.

-- ---------------------------------------------------------------------------
-- 1. Saved places — two or three pinned locations per active demo identity
-- ---------------------------------------------------------------------------

with demo_saved_places (
  phone, label, address, icon, barangay_name, latitude, longitude
) as (
  values
    ('639170000001', 'Home',  'Purok 4, Telaje, Tandag City',                 'home', 'Telaje',                       9.0772, 126.1963), -- Alex Tan
    ('639170000001', 'Market','Tandag Public Market, Bagong Lungsod',         'place','Bagong Lungsod (Poblacion)',   9.0735, 126.1998),
    ('639170000002', 'Home',  'Purok 6, San Isidro, Tandag City',             'home', 'San Isidro',                   9.0708, 126.1941), -- Bebot Lim
    ('639170000002', 'Campus','Surigao del Sur State University, Telaje',     'work', 'Telaje',                       9.0811, 126.2015),
    ('639170000003', 'Home',  'Purok 1, Bagong Lungsod, Tandag City',         'home', 'Bagong Lungsod (Poblacion)',   9.0741, 126.1989), -- Carlo Mendoza
    ('639170000003', 'Terminal','Tandag Bus Terminal, Dagocdoc',              'place','Dagocdoc (Poblacion)',         9.0790, 126.2010),
    ('639170000004', 'Home',  'Purok 3, Mabua, Tandag City',                  'home', 'Mabua',                        9.0902, 126.2088), -- Danilo Cruz
    ('639170000004', 'Workshop','Cruz Auto Repair, Bioto',                    'work', 'Bioto',                        9.0752, 126.1938),
    ('639170000005', 'Home',  'Purok 7, Rosario, Tandag City',                'home', 'Rosario',                      9.0848, 126.2052), -- Danny Reyes
    ('639170000005', 'Seaport','Tandag Seaport, Maticdum',                    'place','Maticdum',                     9.0935, 126.2140),
    ('639170000006', 'Home',  'Purok 2, Awasian, Tandag City',                'home', 'Awasian',                      9.0828, 126.1921), -- Edwin Santillan
    ('639170000006', 'Office','Provincial Government Center, Bongtod',        'work', 'Bongtod Poblacion (East West)',9.0765, 126.2058),
    ('639170000007', 'Home',  'Purok 5, San Agustin Sur, Tandag City',        'home', 'San Agustin Sur',              9.0883, 126.2023), -- Grace Ann Villaflor
    ('639170000007', 'Office','Villaflor Rentals, Telaje',                    'work', 'Telaje',                       9.0798, 126.1988),
    ('639170000008', 'Home',  'Purok 1, Quezon, Tandag City',                 'home', 'Quezon',                       9.0837, 126.2115), -- Isabella Dizon
    ('639170000008', 'Store', 'Dizon Sari-Sari Store, Dagocdoc',    'work', 'Dagocdoc (Poblacion)',         9.0775, 126.2002),
    ('639170000009', 'Home',  'Purok 4, Dagocdoc, Tandag City',               'home', 'Dagocdoc (Poblacion)',         9.0800, 126.2021), -- Jomar Lim
    ('639170000009', 'City Hall','Tandag City Hall, Telaje',                  'work', 'Telaje',                       9.0783, 126.1992),
    ('639170000010', 'Home',  'Purok 2, San Isidro, Tandag City',             'home', 'San Isidro',                   9.0712, 126.1950), -- Jr Derigay (demo)
    ('639170000010', 'Work',  'SurGo Dispatch Hub, Telaje',                   'work', 'Telaje',                       9.0790, 126.1995),
    ('639170000010', 'Terminal','Tandag Bus Terminal, Dagocdoc',              'place','Dagocdoc (Poblacion)',         9.0789, 126.2012),
    ('639170000012', 'Home',  'Purok 6, Telaje, Tandag City',                 'home', 'Telaje',                       9.0768, 126.1971), -- Kd Sotto
    ('639170000012', 'School','Tandag Central Elementary, Bagong Lungsod',    'work', 'Bagong Lungsod (Poblacion)',   9.0730, 126.1994),
    ('639170000013', 'Home',  'Purok 3, San Agustin Norte, Tandag City',      'home', 'San Agustin Norte',            9.0895, 126.2030), -- Marco Villanueva
    ('639170000013', 'Workshop','Marco Car Wash, Bioto',                      'work', 'Bioto',                        9.0748, 126.1942),
    ('639170000014', 'Home',  'Purok 5, Bagong Lungsod, Tandag City',         'home', 'Bagong Lungsod (Poblacion)',   9.0745, 126.2008), -- Marisol Cruz
    ('639170000014', 'Market','Tandag Public Market, Bagong Lungsod',         'place','Bagong Lungsod (Poblacion)',   9.0737, 126.2001),
    ('639170000015', 'Home',  'Purok 1, Mabua, Tandag City',                  'home', 'Mabua',                        9.0910, 126.2096), -- Marlon Uy
    ('639170000015', 'Parts Shop','Uy Motorcycle Parts, Telaje',               'work', 'Telaje',                       9.0780, 126.1975),
    ('639170000016', 'Home',  'Purok 2, Telaje, Tandag City',                 'home', 'Telaje',                       9.0777, 126.1980), -- Nena Villareal
    ('639170000016', 'Airport Rd','Tandag Airstrip Road, San Isidro',         'place','San Isidro',                   9.0695, 126.1935),
    ('639170000017', 'Home',  'Purok 4, Bongtod, Tandag City',                'home', 'Bongtod Poblacion (East West)',9.0760, 126.2062), -- Rhea Puno
    ('639170000017', 'Store', 'Puno Store, Rosario',                'work', 'Rosario',                      9.0845, 126.2048),
    ('639170000018', 'Home',  'Purok 7, Dagocdoc, Tandag City',               'home', 'Dagocdoc (Poblacion)',         9.0808, 126.2032), -- Rico D.
    ('639170000018', 'Garage', 'Rico''s Garage, Quezon',            'work', 'Quezon',                       9.0832, 126.2110),
    ('639170000019', 'Home',  'Purok 6, Awasian, Tandag City',                'home', 'Awasian',                      9.0833, 126.1918), -- Rosalinda Pajo
    ('639170000019', 'Depot', 'Pajo Rentals Depot, Bioto',                    'work', 'Bioto',                        9.0755, 126.1945)
)
insert into public.saved_places (
  id, profile_id, label, address, icon, barangay_id, latitude, longitude
)
select
  md5('surgo:demo:saved-place:' || d.phone || ':' || d.label)::uuid,
  p.id,
  d.label,
  d.address,
  d.icon,
  b.id,
  d.latitude,
  d.longitude
from demo_saved_places d
join public.profiles p
  on regexp_replace(p.phone, '^\+', '') = d.phone
left join public.barangays b
  on b.service_area_id = (
       select id from public.service_areas where is_active
        order by created_at limit 1
     )
 and b.name = d.barangay_name
on conflict (profile_id, label) do update set
  address = excluded.address,
  icon = excluded.icon,
  barangay_id = excluded.barangay_id,
  latitude = excluded.latitude,
  longitude = excluded.longitude,
  updated_at = now();

-- Junel Ramos is suspended and must not look like an active customer: any
-- seeded saved place for him is removed by the rerun of this seed.
delete from public.saved_places sp
 using public.profiles p
 where sp.profile_id = p.id
   and p.account_status = 'suspended'
   and regexp_replace(p.phone, '^\+', '') like '63917000%';

-- ---------------------------------------------------------------------------
-- 2. Favorites — the demo passenger roster stars real riders and listings
-- ---------------------------------------------------------------------------

-- Two favorite riders for the demo Jr account, one for Nena: the same pairs
-- the offline seed described in assets/db/users.json, now referencing real
-- profiles so the display data derives from the database.
with demo_favorite_riders (owner_phone, rider_phone) as (
  values
    ('639170000010', '639170000011'),  -- Jr Derigay stars Junel Ramos
    ('639170000010', '639170000002'),  -- Jr Derigay stars Bebot Lim
    ('639170000016', '639170000002')   -- Nena Villareal stars Bebot Lim
)
insert into public.favorite_riders (id, profile_id, rider_profile_id)
select
  md5('surgo:demo:favorite-rider:' || d.owner_phone || ':' || d.rider_phone)::uuid,
  owner.id,
  rider.id
from demo_favorite_riders d
join public.profiles owner
  on regexp_replace(owner.phone, '^\+', '') = d.owner_phone
join public.profiles rider
  on regexp_replace(rider.phone, '^\+', '') = d.rider_phone
on conflict (profile_id, rider_profile_id) do nothing;

-- Favorite rental listings reference real vehicles by plate, so name, price
-- and owner always come from the live listing.
with demo_favorite_vehicles (owner_phone, plate_number) as (
  values
    ('639170000010', 'NGD 5521'),  -- Jr Derigay stars Alex Tan's Honda Click 125i
    ('639170000016', 'NGD 7714')   -- Nena Villareal stars Rico's Nissan Urvan
)
insert into public.favorite_vehicles (id, profile_id, vehicle_id)
select
  md5('surgo:demo:favorite-vehicle:' || d.owner_phone || ':' || d.plate_number)::uuid,
  p.id,
  v.id
from demo_favorite_vehicles d
join public.profiles p
  on regexp_replace(p.phone, '^\+', '') = d.owner_phone
join public.vehicles v
  on v.plate_number = d.plate_number
on conflict (profile_id, vehicle_id) do nothing;
