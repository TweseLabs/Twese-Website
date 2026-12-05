# Burundi CHW server (fork of simple-server)

This directory is upstream `simpledotorg/simple-server` at `f5323bee` (imported unmodified in its own
commit) plus the Burundi CHW API. Contract: `docs/burundi/api-contract.md` in TweseLabs/Twese-Labs-App (the Android app).
Synthetic data only; not production ready (see `docs/burundi/deployment-checklist.md` in TweseLabs/Twese-Labs-App).

## What was added

| Area | Files |
|---|---|
| Migration (additive: 8 tables + `users.burundi_programme_role`) | `db/migrate/20261204000001_create_burundi_chw_tables.rb`, `db/structure.sql` (Burundi section only) |
| Models | `app/models/{community_area,chw_assignment,patient_chw_assignment,screening_episode,chw_referral,chw_referral_status_event,chw_follow_up_task,chw_contact}.rb`, `concerns/burundi_chw_record.rb`, `concerns/burundi_programme_role.rb` (included in `User`) |
| API | `app/controllers/api/v4/burundi/*`, routes under `/api/v4/burundi` in `config/routes.rb` |
| Prescription guard | `app/controllers/api/v3/prescription_drugs_controller.rb` rejects CHW writes |
| Tests | `spec/requests/api/v4/burundi/*` (28 examples), `spec/factories/burundi_chw.rb` |
| E2E seed | `script/burundi_e2e_seed.rb` (refuses to run outside `RAILS_ENV=test`) |

### Server rules (enforced here, not only in the app)
- **Roles**: `users.burundi_programme_role` in `chw | clinician | field_coordinator | program_admin`;
  `nil` = upstream clinic user. Set by an admin (console/dashboard). Exposed at `GET /api/v4/burundi/me`.
- **CHW scope**: CHWs push and pull screenings, tasks and contacts only for patients assigned to them,
  and only with `chw_user_id` = themselves.
- **Assignments**: a CHW proposes; the server activates if the CHW has an active area assignment
  today and no other CHW holds the patient, otherwise it stays `pending_server_confirmation`.
- **Referrals**: on first receipt the server sets `received` (the clinic's queue) and writes an
  append-only status history; only clinicians at the destination facility may accept,
  mark unable-to-contact or complete (completion requires `outcome_code`); retries are no-ops.
- **Missing patients**: if a pushed record references a patient the server doesn't have yet, the whole
  request gets `409` and nothing is stored, so the phone keeps the records pending and retries.
- **Versioning**: `X-Burundi-Chw-Api-Version` other than `1` → `426`.
- **Paging**: keyset `(updated_at, id)` process token; no record is repeated or skipped across pages.

### Not done yet (server)
- Admin/dashboard UI for roles, areas and assignments (use the Rails console for now).
- Field-coordinator referral closing and reassignment endpoints; aggregate indicators.
- Rejecting CHW writes of medical-history diagnosis fields (the app's registration flow still asks
  CHWs the diagnosis question; both sides must change together).
- Removing upstream integrations not needed in Burundi (Sentry, Twilio, Exotel, DHIS2 config).

## Run locally (what was used to test this)

Ruby **2.7.8** (as upstream pins; on Ubuntu 24.04 build it with OpenSSL 1.1.1 via ruby-build),
PostgreSQL 16, Redis.

```bash
bundle config set --local build.pg_query "--with-cflags=-DHAVE_STRCHRNUL"   # glibc >= 2.38
bundle install
export SIMPLE_SERVER_DATABASE_HOST=localhost SIMPLE_SERVER_DATABASE_USERNAME=<user> SIMPLE_SERVER_DATABASE_PASSWORD=<pw>
RAILS_ENV=test bin/rails db:create
psql -h localhost -U <user> -f db/structure.sql simple-server_test
RAILS_ENV=test bin/rails db:environment:set
RAILS_ENV=test bundle exec rspec spec/requests/api/v4/burundi
```

### Live Android ⇄ server referral test

```bash
# throwaway database, synthetic users/patient, then a server on :3100
psql -h localhost -U <user> -c 'create database "simple-server_test_e2e"' postgres
psql -h localhost -U <user> -f db/structure.sql simple-server_test_e2e
TEST_ENV_NUMBER=_e2e RAILS_ENV=test bin/rails runner script/burundi_e2e_seed.rb > /tmp/e2e.json
TEST_ENV_NUMBER=_e2e RAILS_ENV=test bin/rails server -b 127.0.0.1 -p 3100

# in a checkout of TweseLabs/Twese-Labs-App
./gradlew :app:testQaDebugUnitTest --tests "*ChwReferralServerSyncE2ETest" \
  -PburundiE2eConfig=/tmp/e2e.json -PburundiE2eBaseUrl=http://127.0.0.1:3100/api/
```
The test runs the app's real Room database, `ChwSync` and Retrofit API for two simulated phones
(CHW and clinician) and writes a transcript to `app/build/outputs/burundi-e2e/transcript.txt`.
