# SurGo Demo Accounts

> **This file contains no PINs, passwords, or secret values, and it must stay
> that way.** The repository has remote copies. Real credentials live in a
> password manager or a private file outside the repository, never in Markdown,
> JSON, `.env` examples, issues, or commits.

## Account inventory

| Surface | Account | How it signs in | Usable for the defense? |
| --- | --- | --- | --- |
| Offline demo build | Existing seed identities ACC003 / ACC006 / ACC002 / ACC007 | Account number or phone + OTP `123456`, then a device PIN | **Yes**, with `--dart-define=SURGO_DEMO_AUTH=true` |
| Flutter app (normal build) | 19 fictional demo people (18 active, 1 suspended) | Philippine mobile number + their own server-verified 6-digit PIN | **Yes** — all 19 have PIN rows; 18 are unbanned. Re-verified 2026-12-03; PINs kept privately |
| Flutter app (normal build) | Real phone registration | PH mobile number + SMS OTP | **Yes**, after registering on the demo device |
| Flutter app (normal build) | Google account | Google OAuth through Supabase | **Yes**, once the OAuth redirect URI and test user are configured |
| Admin dashboard | Operator's account | Email + password in Supabase Auth | **Yes**, password known only to the operator |

The 19 demo people have email addresses so the hosted rows and dashboard are
complete, but **no email password is created, issued, or required for demo
login**. Their sign-in credential is phone + PIN.

## Quick switch for the demo (verified against Supabase 2026-12-03)

Current hosted state: **19 demo people** exist, **18 are active and unbanned**,
and **Junel Ramos is suspended and banned**. All 19 have a PIN row, and the
`demo-login` Edge Function is deployed and active.

**To switch accounts:** **Profile → Sign out** → on the sign-in screen tap
**Continue with Demo** → enter the **Demo phone number** (for example
`09170000002`) and the **Demo PIN** → **Sign in**. A successful sign-in opens
that person's dashboard directly; hosted demo identities do not ask for a second
device PIN.

**PINs are private and are not in this repository.** They live in the file the
provisioning tool wrote outside the repo:

`%USERPROFILE%\surgo-demo-credentials\demo-pins-<stamp>.json`

Open the latest one before the demo and keep it off-screen while presenting:

```powershell
notepad (Get-ChildItem "$env:USERPROFILE\surgo-demo-credentials\demo-pins-*.json" |
  Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
```

### Recommended accounts by demo role

Use these prepared people so the demo does not depend on changing roles live.
Approved roles are from `public.user_roles`; capabilities are from
`public.provider_profiles.capabilities`.

| Demo role | Use this person | Phone | Approved roles | Capabilities / listings |
| --- | --- | --- | --- | --- |
| Passenger | Nena Villareal | `+63 917 000 0016` | passenger | Passenger-only, clean starting account |
| Rider (rides) | Bebot Lim | `+63 917 000 0002` | passenger, earner | rides, deliveries |
| Rider + Pasuyo | Carlo Mendoza | `+63 917 000 0003` | passenger, earner | rides, errands |
| Rider + Pasuyo + deliveries | Jr Derigay | `+63 917 000 0010` | passenger, earner, rider, vehicle_owner | rides, errands, deliveries; 8 vehicles |
| Vehicle owner (motorcycle/van) | Grace Ann Villaflor | `+63 917 000 0007` | passenger, vehicle_owner | 2 active: Honda Click 125i, Suzuki Ertiga |
| Vehicle owner (truck/SUV) | Danilo Cruz | `+63 917 000 0004` | passenger, vehicle_owner | 2 active: Isuzu D-Max, Toyota Fortuner |
| Suspended-account test | Junel Ramos | `+63 917 000 0011` | passenger, earner | Must be refused even with the right PIN |

> **Role note:** most earners carry the `earner` role, not `rider`. The app opens
> Rider mode for either `rider` **or** `earner` (`AppState.availableModes`).
> `provider_profiles.capabilities` then decides whether that account sees rides,
> errands/deliveries, or both. Approving `earner` is what unlocks Rider mode;
> holding only `passenger` does not, even when a provider profile exists.

## Offline presentation build

Run the same app against the local seed instead of Supabase:

```bash
flutter run --dart-define=SURGO_DEMO_AUTH=true
```

| Demo role | Account number | Identity | Phone | OTP |
| --- | --- | --- | --- | --- |
| Passenger | `ACC003` | Nena Villareal | `+63 918 335 2290` | `123456` |
| Rider | `ACC006` | Bebot Lim | `+63 926 771 3390` | `123456` |
| Vehicle owner | `ACC002` | Grace Ann Villaflor | `+63 917 220 4411` | `123456` |
| Helper (Pasuyo) | `ACC007` | Carlo Mendoza | `+63 927 882 4415` | `123456` |

- The login box accepts either the account number or the phone number. The OTP
  screen shows the preview code.
- The session is written to `SharedPreferences` under `surgo.demo.session`.
  Closing and reopening the app keeps the same person signed in, but the
  dashboard is replaced by a PIN lock.
- The default device PIN is `123456`. Change it under **Profile → Account
  Settings → App PIN** (each role's profile screen uses the same settings page).
- **Forgot PIN?** on the lock screen signs out and resets the PIN to the default,
  so the next OTP sign-in is not locked behind a forgotten PIN.
- This mode makes no Supabase call and ignores `SURGO_DATA_SOURCE`; it is a
  local seed demo. Without the flag, Supabase Auth and the normal data source
  behave exactly as before.
- `ACC001` (Jr Derigay) also works and keeps all four roles, but the four rows
  above are the prepared presentation identities.

## 1. Flutter phone accounts

Real users register in the app with a phone number they control and sign in with
the SMS OTP. A new account starts as **passenger only**.

1. **Register** → enter the phone number → receive the SMS OTP → enter it.
2. For Rider and Vehicle Owner, open **Profile → Verification**, start each
   verification, attach the demo documents, and submit. The prototype
   auto-approves after about five seconds. The unlock lasts for the session;
   restarting the app returns the account to passenger-only.
3. For Pasuyo, switch to Rider and enable **Errands** in the Rider profile.

The phone number and the OTP are the credentials. Neither belongs in this
repository.

## 2. Google sign-in

Google sign-in goes through Supabase, so there is no local password to record.
The Google account's password is managed by Google.

Before relying on it:

- Add `https://lrhgktxmavnhjatqzbzr.supabase.co/auth/v1/callback` to the Google
  OAuth client's **Authorized redirect URIs** (the current
  `redirect_uri_mismatch` error comes from this missing entry).
- Keep `io.supabase.surgo://login-callback` in Supabase's **Redirect URLs**.
- If the OAuth consent screen is in **Testing**, add the demo Google account as
  a test user.

## 3. Admin dashboard

The admin dashboard uses the operator's real Supabase account:

- It has an **email identity only** — no phone and no Google identity — so it
  cannot sign into the Flutter app.
- Its approved roles are `passenger` and `admin`.
- The password was set in the Supabase dashboard and is known only to the
  operator. It is not recoverable from this repository; if it is lost, reset it
  in Supabase Auth.
- The helper tools read the account identifiers from
  `SURGO_REAL_USER_EMAIL` / `SURGO_REAL_USER_ID` in the environment. Their
  values are intentionally not committed.

Do not write this account's email or password into a tracked file. Supply the
credentials out-of-band at the defense.

## 4. Hosted demo login: phone + PIN (provisioned 2026-11-11, live-verified 2026-12-03)

### Architecture

| Piece | Location | Role |
| --- | --- | --- |
| PIN store | `private.demo_access` in `20261111140000_demo_pin_access.sql` | One PBKDF2-SHA256 hash plus lockout state per auth user |
| PIN RPCs | same migration: `set_demo_access`, `demo_login_reserve_attempt`, `demo_login_record_success`, `demo_login_clear_lockout` | `SECURITY DEFINER`, `search_path = ''`, service-role-only `EXECUTE`; no browser or `anon` access |
| Login endpoint | `supabase/functions/demo-login` (`verify_jwt = false`) | Normalizes the phone, reserves an attempt atomically, verifies the PIN, checks account status, and returns a GoTrue session |
| SMS hook | `supabase/functions/send-sms` + `demo_numbers.ts` | Refuses every demo number before Semaphore is called; real-user OTP delivery is unchanged |
| App client | `SupabaseAuthRepository.signInWithDemoPin` | Calls the function and adopts the returned session with `recoverSession` |
| App screen | **Continue with Demo** on the sign-in screen | Opens the hosted demo phone + PIN form; the offline demo build keeps its account-number + OTP flow instead |
| Provisioning | `supabase/tools/provision_demo_accounts.mjs` | Dry-run by default; updates the 19 existing auth rows and writes each PIN hash |
| Unlock | same tool, `--unlock --credentials <file>` | Clears a lockout without rotating the PIN; needs the service key and its own confirmation token |
| Verifier | `supabase/tools/verify_demo_accounts.mjs` | Signs every demo account in and re-checks role and row isolation |

Design rules baked into the pieces above:

- The PIN is compared **on the server only**. The Flutter bundle contains no
  PIN, no hash, and no demo credential.
- Hashes are PBKDF2-SHA256, 210,000 iterations, a 16-byte random salt, and a
  32-byte derived key (`pbkdf2-sha256$<iterations>$<salt>$<hash>`). The SQL check
  constraint rejects any other shape.
- `demo_login_reserve_attempt` consumes one attempt under a row lock **before**
  the Edge Function verifies the PIN, so parallel requests cannot exceed five
  verifications per 15-minute window. The reservation that sets the lock still
  verifies its own PIN; only a later request reports `was_locked` and gets `429`
  without consuming or extending the window. A correct PIN clears the counter.
- The endpoint answers unknown numbers with the same generic failure and runs a
  dummy PBKDF2 verification, so response content and timing do not reveal which
  numbers exist. A real (non-demo) phone never has a reservation row, so it can
  never produce a `429`.
- A suspended profile (Junel Ramos) receives `403 account_unavailable` even
  with the correct PIN. Provisioning never writes `profiles.account_status`,
  never unbans him, and keeps him banned.
- Failed, locked, suspended, and misconfigured responses never include a
  session, token, or backend SQL text.
- Every authentication response carries `Cache-Control: no-store`; the session
  never comes from an intermediary cache.
- Admin operations use the service key, but the `/auth/v1/verify` token
  exchange uses the publishable key instead.
- All 19 auth emails are reserved `@surgo-demo.test` addresses. The domain has
  no MX, so recovery and magic-link mail cannot reach a real inbox, and no
  email password exists or is required.
- `surgo_demo` is trusted only in `app_metadata`, which only the service role
  can write. The old user-writable `user_metadata` copy is stripped, so a
  client cannot mark itself as a demo account.

### What provisioning changes, per existing profile id

- Re-asserts the ban first, then confirms the synthetic email and assigned
  phone on the existing `auth.users` row while the account is still banned.
  The ban is lifted **last**, and only for active profiles.
- Repairs the seeded auth row before any admin API call: GoTrue only lists
  users whose `instance_id` is the zero UUID, scans token columns that must not
  be NULL, and cannot parse an `'infinity'` ban. The repair is idempotent and
  keeps the ban; only the final unban lifts it.
- Repairs the missing email identity row that SQL-seeded users need, so the
  account is complete in GoTrue. This grants no password or email login.
- Marks the account `surgo_demo: true` in `app_metadata` and
  `surgo_onboarded: true` in user metadata, and removes any old
  `surgo_demo` key from user metadata.
- Replaces every existing address with a unique reserved
  `<name>@surgo-demo.test` address and mirrors it onto the profile.
- Replaces every phone with a unique number from the assigned block below and
  normalizes it to E.164. No seeded number is reused, because ownership of the
  seeded numbers cannot be verified.
- Writes a freshly generated, unique 6-digit PIN hash for each account. The
  plaintext PIN is written only to a file **outside the repository**, is
  rewritten atomically after every account, and is read back before that
  account is unbanned. Synced folders (OneDrive, Dropbox, Google Drive, iCloud,
  Box) and existing files are refused.
- Any failure re-bans the account. A partly provisioned account is never left
  usable.
- Changes no `profiles.account_status`, no role, and no wallet, ride, rental,
  Pasuyo, or transaction row.

### Deployment and run order (after approval)

```bash
# 1. Apply the PIN migration through the Management API SQL channel used for
#    every earlier migration. Do not use `supabase db push`: the hosted
#    migration history does not match a fresh local stack.

# 2. Deploy the login endpoint and the updated SMS hook. The demo-login
#    function reads SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and the platform's
#    publishable/anon key; no extra secret is required.
supabase functions deploy demo-login --project-ref <project-ref>
supabase functions deploy send-sms --project-ref <project-ref>

# 3. Read-only plan against the hosted project (no writes).
node supabase/tools/provision_demo_accounts.mjs

# 4. Apply only after the plan is approved and the service key is supplied
#    locally. The token is exact; anything else refuses to write.
SURGO_DEMO_PROVISION=confirm-19-demo-pins \
SUPABASE_SERVICE_ROLE_KEY=<server-only key> \
  node supabase/tools/provision_demo_accounts.mjs --apply --verify-login

# 5. Read-only verification of all 19 accounts. GoTrue rate-limits session
#    verification per IP and a full run makes ~39 calls, so pace it; every
#    assertion still runs. A full paced run takes about 8-9 minutes.
SURGO_VERIFY_PACE_MS=28000 node supabase/tools/verify_demo_accounts.mjs \
  --credentials "$USERPROFILE/surgo-demo-credentials/demo-pins-<stamp>.json"

# Lockout recovery, only if an account is locked out during a rehearsal:
SURGO_DEMO_UNLOCK=confirm-demo-unlock \
SUPABASE_SERVICE_ROLE_KEY=<server-only key> \
  node supabase/tools/provision_demo_accounts.mjs --unlock \
    --credentials "$USERPROFILE/surgo-demo-credentials/demo-pins-<stamp>.json"
```

The service-role key is read from the environment only, is never printed, and
never appears in the app. The PIN file is created with owner-only permissions,
is refused inside the repository and in synced folders, and is never
overwritten.

In the Flutter app, tap **Continue with Demo** on the sign-in screen, then enter
the **Demo phone number** in `09XXXXXXXXX` or `+639XXXXXXXXX` form and the
**Demo PIN**; both phone forms normalize to E.164. A successful sign-in opens the
dashboard directly — demo identities do not show a second device PIN.
**Profile → Account Settings** therefore omits the App PIN tile for them.

### Complete 19-person mapping (verified live against Supabase 2026-12-03)

`Account` is the offline seed account from `assets/db/accounts.json`; the eight
archived people have none. The phone numbers, roles, capabilities, status, and
UUIDs below were read from the hosted project on 2026-12-03. Every hosted demo
account uses the assigned number and reserved `.test` address; no seeded phone
or `@email.com` address is retained.

| Person | Account | Profile / auth UUID | Approved roles | Earner capabilities | Status | Phone (E.164) | Email |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Alex Tan | *(archived)* | `3f6cbb9b-9a43-af30-7d51-03f3a179499f` | passenger, vehicle_owner | — | active | `+639170000001` | alex.tan@surgo-demo.test |
| Bebot Lim | `ACC006` | `ed2aa82a-f064-9589-b57d-24f7c1820f3f` | passenger, earner | rides, deliveries | active | `+639170000002` | bebot.lim@surgo-demo.test |
| Carlo Mendoza | `ACC007` | `f0be59a4-1186-ebe9-bcbb-8ecab26716bc` | passenger, earner | rides, errands | active | `+639170000003` | carlo.mendoza@surgo-demo.test |
| Danilo Cruz | `ACC004` | `043bb2a5-4aa9-0680-c252-0ec4aa5e5a7c` | passenger, vehicle_owner | — | active | `+639170000004` | danilo.cruz@surgo-demo.test |
| Danny Reyes | `ACC008` | `f4ad1842-a5ff-c9e3-9b43-d141b0f0745e` | passenger, earner | rides | active | `+639170000005` | danny.reyes@surgo-demo.test |
| Edwin Santillan | `ACC009` | `e5f153af-2b86-ddcd-3ace-fb16a216a0da` | passenger | rides, errands, deliveries | active | `+639170000006` | edwin.santillan@surgo-demo.test |
| Grace Ann Villaflor | `ACC002` | `2db06d3b-a51d-e5a7-f9d7-2b459fc14694` | passenger, vehicle_owner | — | active | `+639170000007` | grace.ann.villaflor@surgo-demo.test |
| Isabella Dizon | `ACC010` | `d3a8847f-82ba-7ea9-af85-b773c71205fb` | passenger, earner, vehicle_owner | rides | active | `+639170000008` | isabella.dizon@surgo-demo.test |
| Jomar Lim | *(archived)* | `41f801ff-8cc1-e8dc-e475-7d174f5ad610` | passenger, earner | rides | active | `+639170000009` | jomar.lim@surgo-demo.test |
| Jr Derigay | `ACC001` | `19aa7137-bdef-93ed-1610-0139c328cf0e` | passenger, earner, rider, vehicle_owner | rides, errands, deliveries | active | `+639170000010` | jr.derigay@surgo-demo.test |
| Junel Ramos | *(archived)* | `3a47be71-1288-3dd1-428b-43cd444316d6` | passenger, earner | rides | **suspended — banned, login refused** | `+639170000011` | junel.ramos@surgo-demo.test |
| Kd Sotto | *(archived)* | `55b85eed-6ef1-a9b9-cf5d-8fec8cbfb508` | passenger, earner | rides | active | `+639170000012` | kd.sotto@surgo-demo.test |
| Marco Villanueva | `ACC011` | `c8c331f0-856a-8315-92b8-25e6a1340d1b` | passenger | — | active | `+639170000013` | marco.villanueva@surgo-demo.test |
| Marisol Cruz | *(archived)* | `d323a372-5f50-eeb3-8704-934baaca7d82` | passenger | — | active | `+639170000014` | marisol.cruz@surgo-demo.test |
| Marlon Uy | *(archived)* | `2bd7c3b2-e16c-3484-79fd-a1dc6483ffa2` | passenger, earner | rides | active | `+639170000015` | marlon.uy@surgo-demo.test |
| Nena Villareal | `ACC003` | `6e8dbe00-d9da-bfe0-71bc-0922bcaf5a79` | passenger | — | active | `+639170000016` | nena.villareal@surgo-demo.test |
| Rhea Puno | *(archived)* | `d587f6ac-8df2-c405-fa63-451c7b9cde00` | passenger | — | active | `+639170000017` | rhea.puno@surgo-demo.test |
| Rico D. | *(archived)* | `47ca4ef2-7325-73b2-2c37-d802e3595b2e` | passenger, vehicle_owner | — | active | `+639170000018` | rico.d@surgo-demo.test |
| Rosalinda Pajo | `ACC005` | `ead213ad-285a-a69b-6a89-2f587ad3fcf5` | passenger, vehicle_owner | — | active | `+639170000019` | rosalinda.pajo@surgo-demo.test |

Active vehicle listings by owner (live count): Jr Derigay 4 active (Yamaha Mio
2025, Toyota HiAce Van, Etramax Motorcycle, Isuzu Elf Truck), Rico D. 4 active
(tricycle, two vans, motorcycle), Grace Ann Villaflor 2 active (Honda Click
125i, Suzuki Ertiga), Danilo Cruz 2 active (Isuzu D-Max, Toyota Fortuner),
Rosalinda Pajo 2 active (Yamaha Fazzio, Toyota Avanza), Alex Tan 1 active
(Yamaha Mio i125). **Isabella Dizon has the `vehicle_owner` role but no
vehicles**, so do not use her for the rental demo.

No demo account holds the `admin` role. The operator's real account is not part
of this table and is never touched. **Junel Ramos stays suspended and banned**:
his profile status is not changed, he is never unbanned, and the login endpoint
refuses his PIN.

The offline presentation build still uses the seed contact numbers shown in
section 4 for its four prepared identities (Nena `0918 335 2290`, Bebot
`0926 771 3390`, Grace `0917 220 4411`, Carlo `0927 882 4415`). That build is
local-only and sends no SMS; the hosted demo accounts above are separate and
use the assigned block. Their hosted PINs come from the private credential file,
not from this document.

### What the verifier checks

The credentials file is validated before any network call: every `user_id` must
be a UUID, every phone must normalize to a PH mobile, every PIN must be six
digits, and every email must be a reserved `@surgo-demo.test` address.

For every active account it first proves a wrong PIN gets a generic `401` (on
the first active account only, and never using that account's own PIN), then
signs in twice (E.164 and `09…` form), confirms the session user id equals the
profile id, checks the synthetic email on the session and profile, and requires
`app_metadata.surgo_demo`. It then proves the account cannot read another demo
person's profile, roles, wallet, wallet transactions, notifications, or device
tokens. It also checks the ride/rental/Pasuyo policies (only own participation,
plus the documented shared-open visibility) and that no demo account is an admin
or can read the admin audit log.

For suspended accounts it proves a wrong PIN and the correct PIN both fail, and
that the profile is still suspended. It writes nothing, prints no PIN or token,
and needs no service-role key.

### Approval checklist

- [ ] The mapping above (phones, emails, roles, suspended status) is accepted.
- [ ] Confirming that all 19 numbers are freshly assigned and no seeded number
      is retained.
- [ ] Confirming that no email password is created or needed for demo login.
- [ ] Confirming the PIN model: PBKDF2-SHA256 server-side, atomic reservation,
      five attempts, a 15-minute lock, no PIN in the bundle.
- [ ] Confirming the SMS denylist deployment alongside `demo-login`.
- [ ] Confirming the migration and both function deployments are allowed on the
      hosted project.
- [ ] Receiving the private PIN file location (outside the repository and any
      synced folder) so the defense can use it.

## 5. Private credential template

Keep any filled version **outside the repository** and outside any synced folder
(OneDrive, Dropbox, Google Drive, iCloud, Box). Never commit it. The
provisioning tool writes the demo PINs to
`%USERPROFILE%\surgo-demo-credentials\demo-pins-<stamp>.json`.

```json
{
  "demoPins": {
    "file": "<absolute path to demo-pins-<stamp>.json, outside the repository>",
    "notes": "One row per demo person: phone, PIN, profile id. Owner-only permissions."
  },
  "realFlutterAccount": {
    "phone": "<phone number you control>",
    "otp": "<received by SMS at sign-in time>",
    "notes": "Starts passenger-only; unlock Rider/Vehicle Owner in-session via Profile > Verification."
  },
  "adminDashboard": {
    "email": "<operator email>",
    "password": "<from your password manager>",
    "notes": "Email identity only; cannot sign into Flutter."
  },
  "google": {
    "account": "<Google account added as an OAuth test user>",
    "notes": "No password stored here."
  }
}
```

## 6. Pre-defense checks

- [ ] The offline build starts with `--dart-define=SURGO_DEMO_AUTH=true`.
- [ ] Each of the four account numbers signs in with OTP `123456` and lands on
      its own dashboard.
- [ ] The default device PIN `123456` unlocks a reopened offline session.
- [ ] The migration and `demo-login` / `send-sms` functions are deployed (both
      are ACTIVE on the hosted project as of 2026-12-03).
- [ ] The provisioning plan was reviewed, then applied with the exact token.
- [ ] 19 PIN rows exist; 18 demo accounts are active/unbanned and Junel Ramos is
      still suspended.
- [ ] `verify_demo_accounts.mjs` passes for all 19 accounts.
- [ ] The private PIN file for tomorrow is open and matches the 19 phone numbers
      in the mapping table.
- [ ] Nena (`...0016`, passenger), Bebot (`...0002`, rider), Carlo
      (`...0003`, Pasuyo/errands), Grace (`...0007`, vehicle owner), and Jr
      (`...0010`, all roles) each sign in with **Continue with Demo** and open
      the expected dashboard without asking for a second PIN.
- [ ] A suspended demo account (Junel Ramos, `...0011`) is refused even with the
      correct PIN.
- [ ] Requesting an SMS OTP for a demo number fails without sending an SMS,
      while a real demo phone still receives its OTP.
- [ ] The Flutter account can unlock Rider and Vehicle Owner in-session.
- [ ] The admin dashboard login works with the operator account.
- [ ] Google sign-in reaches the consent screen without
      `redirect_uri_mismatch`.
- [ ] No credential file is staged: run `git status` before committing.
