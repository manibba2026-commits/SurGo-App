-- Completes the hosted demo roster: every approved role gets the wallet and
-- provider profile it needs, so no signed-in account lands on an empty wallet
-- screen or a broken earner home.
--
-- This is the additive counterpart to `demo-data.sql`. It only INSERTS rows
-- that are missing; existing wallets, balances and profiles are never
-- rewritten. Every new wallet reconciles by construction: the single opening
-- `adjustment` credit equals the wallet balance, so the ledger replay equals
-- the balance exactly like the existing demo wallets.
--
-- Safe to rerun: wallet ids are deterministic (md5 of profile + account type)
-- and the opening transaction is only written for a wallet with an empty
-- ledger.
--
-- Opening balances follow the demo convention:
--   * passenger: ₱300–₱1,199, varied deterministically per profile
--   * earner:    the profile's completed ride/Pasuyo provider payouts (capped
--                at ₱3,000.00), or ₱200–₱499 when there is no history yet
--   * provider:  the profile's completed rental provider payouts (capped at
--                ₱4,500.00), or ₱500–₱799 when there is no history yet
--
-- Seeded ledger rows are marked is_simulated = true, so the admin finance
-- view keeps them out of real revenue like the rest of the demo activity.

-- ---------------------------------------------------------------------------
-- 1. Passenger wallets for approved passengers
-- ---------------------------------------------------------------------------

insert into public.wallet_accounts (id, profile_id, account_type, currency, balance_centavos)
select distinct
  md5('surgo:demo:wallet:' || ur.profile_id || ':passenger')::uuid,
  ur.profile_id,
  'passenger'::public.wallet_account_type,
  'PHP',
  30000 + (
    (('x' || substr(md5(ur.profile_id::text || ':passenger'), 1, 7))::bit(28)::bigint % 900)
    * 100
  )
from public.user_roles ur
where ur.role = 'passenger'
  and ur.status = 'approved'
  and not exists (
    select 1 from public.wallet_accounts w
     where w.profile_id = ur.profile_id
       and w.account_type = 'passenger'
  )
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 2. Earner wallets for approved earners
-- ---------------------------------------------------------------------------

insert into public.wallet_accounts (id, profile_id, account_type, currency, balance_centavos)
select distinct
  md5('surgo:demo:wallet:' || ur.profile_id || ':earner')::uuid,
  ur.profile_id,
  'earner'::public.wallet_account_type,
  'PHP',
  case
    when coalesce(h.total_centavos, 0) > 0
      then least(h.total_centavos, 300000)
    else 20000 + (
      (('x' || substr(md5(ur.profile_id::text || ':earner'), 1, 7))::bit(28)::bigint % 300)
      * 100
    )
  end
from public.user_roles ur
left join (
  select st.provider_id, sum(st.provider_payout_centavos) as total_centavos
    from public.service_transactions st
   where st.service_type in ('ride', 'pasuyo')
     and st.status = 'completed'
   group by st.provider_id
) h on h.provider_id = ur.profile_id
where ur.role = 'earner'
  and ur.status = 'approved'
  and not exists (
    select 1 from public.wallet_accounts w
     where w.profile_id = ur.profile_id
       and w.account_type = 'earner'
  )
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 3. Provider wallets for approved vehicle owners
-- ---------------------------------------------------------------------------

insert into public.wallet_accounts (id, profile_id, account_type, currency, balance_centavos)
select distinct
  md5('surgo:demo:wallet:' || ur.profile_id || ':provider')::uuid,
  ur.profile_id,
  'provider'::public.wallet_account_type,
  'PHP',
  case
    when coalesce(h.total_centavos, 0) > 0
      then least(h.total_centavos, 450000)
    else 50000 + (
      (('x' || substr(md5(ur.profile_id::text || ':provider'), 1, 7))::bit(28)::bigint % 300)
      * 100
    )
  end
from public.user_roles ur
left join (
  select st.provider_id, sum(st.provider_payout_centavos) as total_centavos
    from public.service_transactions st
   where st.service_type = 'rental'
     and st.status = 'completed'
   group by st.provider_id
) h on h.provider_id = ur.profile_id
where ur.role = 'vehicle_owner'
  and ur.status = 'approved'
  and not exists (
    select 1 from public.wallet_accounts w
     where w.profile_id = ur.profile_id
       and w.account_type = 'provider'
  )
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 4. Opening ledger credit for every wallet this seed created
-- ---------------------------------------------------------------------------

-- Only wallets with an empty ledger get an opening row, so reruns never
-- double-credit and existing demo wallets keep their imported history.
insert into public.wallet_transactions (
  id, wallet_account_id, transaction_type, direction, amount_centavos,
  balance_after_centavos, external_reference, description, is_simulated
)
select
  md5('surgo:demo:wallet-txn:' || w.id)::uuid,
  w.id,
  'adjustment'::public.wallet_transaction_type,
  'credit',
  w.balance_centavos,
  w.balance_centavos,
  'demo-seed/opening',
  'Opening balance',
  true
from public.wallet_accounts w
where not exists (
  select 1 from public.wallet_transactions t
   where t.wallet_account_id = w.id
)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 5. Provider profiles for approved earners without one
-- ---------------------------------------------------------------------------

-- provider_profiles carries at most one row per profile (unique profile_id),
-- so this only fills genuine gaps and never overwrites an existing row.
insert into public.provider_profiles (
  id, profile_id, provider_type, capabilities, is_available, service_area_id
)
select distinct
  md5('surgo:demo:provider-profile:' || ur.profile_id)::uuid,
  ur.profile_id,
  'earner'::public.provider_type,
  '{rides}'::public.earner_capability[],
  false,
  (select id from public.service_areas where is_active order by created_at limit 1)
from public.user_roles ur
where ur.role = 'earner'
  and ur.status = 'approved'
  and not exists (
    select 1 from public.provider_profiles pp
     where pp.profile_id = ur.profile_id
  )
on conflict (profile_id) do nothing;
