# Seed size removal release and recovery

This is a **prepared release**, not a record of a production deployment. Production remains unchanged. Implementation and synthetic validation are on `codex/remove-seed-size`; the handoff commit is the branch HEAD reported with this package. See [design](../03_Data/seed_size_removal_design.md) and [validation](../03_Data/seed_size_removal_validation.md).

## Targets and authority

| Target | Identity | Authorized action in the implementation run |
| --- | --- | --- |
| Production | Supabase `StevensSeedsIMV2`, reference `qbjxelxzcamsnghqyxbi` | Read-only catalog and aggregate discovery |
| Synthetic | Docker container `ssim-size-db`, database `ssim_size_synthetic`, local PostgreSQL 17 + Supabase Auth v2.187.0 + PostgREST v14.1 | Bootstrap, synthetic fixtures, migrations, authenticated write/security/recovery tests |

Do not use `current_database() = 'postgres'` as proof of a hosted project's identity. Verify the selected project's reference in the management connection/dashboard and the credential binding before any write. Never copy production credentials into the test scripts. The scripts deliberately accept no database URL or hosted project selector. No paid resources are needed.

No hosted migration, deployment, merge, auto-deployed-branch push, production backup restore, or production write is authorized by the implementation prompt. One approval of the concrete branch/commit and the coordinated release below is required before proceeding. Separate destructive recovery is outside a normal release approval.

## Tested migration package

Apply these exact files in order; each contains its own transaction:

1. `20261205002044_seed_size_freeze.sql`: private release-control table and write-gate triggers. Commit this first so the freeze survives a later migration failure. It does not alter the old view contracts.
2. `20261205002228_seed_size_contract.sql`: lock affected tables; verify column types and known view definitions; capture private schema/security metadata and conservation baselines; archive all sizes and original receipt/verification rows; consolidate receipts/year-end; rebuild 26 explicitly enumerated views; remove all eight active columns, six validation triggers and obsolete size indexes; verify conservation before committing. No blanket `DROP CASCADE`.
3. `20261205002247_size_free_transactions.sql`: install the shared, authenticated SECURITY INVOKER transaction RPC, internal RLS idempotency ledger, FK ownership checks and operation-aware allocation; protect the SQL fallback from write/internal entry points.

The CLI generated these versions with `supabase migration new`, using CLI 2.83.0 after inspecting `--help`. CLI 3.5.0 could not create its user configuration in the restricted runtime. Migrations were executed with `psql -v ON_ERROR_STOP=1` against the fixed synthetic container, not recorded as production catalog entries.

Production's migration ledger has nine entries despite the larger repository history. **Do not run an indiscriminate `supabase db push`, replay `0001`–`0039` remotely, or mark old migrations applied to hide drift.** Use an approved scoped migration operation for only the three new scripts, or the established administrator runner against the explicitly verified production connection. Record the actual returned catalog versions and file SHA-256s. If a runner supplies its own transaction, verify its handling of the scripts' explicit transaction boundaries in the staging rehearsal; do not silently strip boundaries during a live release.

## Reproduce validation locally

From the repository root:

```sh
npm ci --cache /tmp/ssim-npm-cache
scripts/seed-size-removal/start-local.sh
python3 scripts/seed-size-removal/validate.py
npm test
npx tsc --noEmit
npm run lint
npm run build
```

The local helper uses only localhost ports 55432–55434 and an isolated Docker network. The full Supabase CLI stack could not fit its PostgreSQL image under the environment's Docker VFS disk quota, so the tested stack uses a smaller PostgreSQL image with real Supabase Auth and PostgREST. `auth-functions.sql` contains the actual live JWT claim readers; auth is not stubbed. `bootstrap.sql` is generated from the captured authoritative public catalog, including numeric precision, constraints, indexes, triggers, policies, view definitions and role grants. It contains no production rows. It is **not a production migration**.

`validate.py` intentionally resets only the named synthetic database's application schemas, preserving its local Auth users. Its synthetic fixture covers signed receipt groups, multiple owners/seasons/customers/packages/treatments, existing linked and NULL-linked movements, stored decimal financial values, and staging. Never point any synthetic check at production.

For headless UI checks, run `local-gateway.py` on localhost:55435, start Next on port 3000 with a locally generated synthetic anon JWT and `NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:55435`, then run `node scripts/seed-size-removal/browser.cjs`. The current Cloud runtime already has Playwright and Chromium. The browser script refuses remote application URLs. Screenshots are local ignored artifacts; no Auth session/token file belongs in Git.

## Coordinated production release after approval

1. Identify and record the approved code commit, target reference, current deployed app commit, migration files/hashes, operator and release time. The repository baseline is not proof of what is deployed.
2. Verify a current recoverable backup/PITR point and the operational ability to restore it into a separate recovery target. Never restore it over newer legitimate transactions as a routine rollback.
3. Run `supabase/seed-size-removal/preflight.sql` read-only as an administrator, with `psql -f` so its relative `\ir conservation.sql` resolves correctly. Keep outputs in a private release record outside Git. Refresh the full schema inventory and compare it with `production-schema-before.json`. New counts are normal. Any changed dependency, incoming reference, role, policy, type, package normalization, function or view needs review; do not force the old script through drift.
4. Confirm `ssim_size_audit` and `ssim_internal` are absent from the production Data API's exposed schemas. Confirm ordinary roles have no archive schema/table access. Verify the narrow private write-gate trigger is the only new SECURITY DEFINER function: it only checks release state and the contract marker and cannot read or mutate business rows.
5. Put the site in the deployment platform's maintenance state and apply migration 1. The database gate is the enforced freeze: existing transactions drain behind DDL locks; subsequent legacy/direct writes fail even if an old browser, job or agent session stays open. Test that a normal authenticated legacy write is rejected. Re-run preflight **after the freeze** to capture the final current baseline.
6. Apply migrations 2 and 3. Assertions abort the entire contract transaction on drift, owner mismatch, incoming receipt FKs, numeric overflow, incomplete archive, duplicate new keys, or conservation failure. If any fails, retain the committed freeze and investigate; no partial contract changes should survive.
7. Run `postflight.sql` read-only. Expect zero active size columns/indexes/corn triggers and zero duplicate final keys; complete mappings for every original receipt/year-end ID; exact equality of archived before/after controls; retained orders/items/movements/headers, original replant references, explicit NULL links and stored financial values. Inspect the rebuilt views' grants and invoker properties and the private archive's RLS/grants. Reload schema cache with `NOTIFY pgrst, 'reload schema'` (also included in the scripts).
8. Deploy the approved application commit while the database remains frozen. Invalidate old assets/sessions as appropriate and require users to refresh. Verify the new app selects no legacy columns and calls `ssim_write_v1`. A stale browser holding a consolidated-away receipt ID fails safely and must refresh; no cross-row alias is guessed.
9. Validate authenticated A/B reads, anonymous denial, archive denial and the intended API view shapes in the actual deployment. Keep release-time transactional smoke writes within an explicitly approved test account and document their effects; do not inject synthetic production transactions without that approval. Run the hosted security/performance advisors and review changes against the read-only discovery baseline.
10. After verifying code/schema readiness, execute the **approved** `supabase/seed-size-removal/release.sql`. It requires the conservation run and final schema, then clears the freeze. The permanent contract gate still rejects old direct transaction writes. Verify the approved real workflow, staging reservation release, printing and inventory/report totals. Record code/deployment/migration identities and actual checks. Resume ordinary traffic.

The destructive contract is deliberately under an enforced maintenance window; this is not a rolling compatibility release. Users cannot continue with the old application through the schema cutover. Phase 1 preserves old read contracts while frozen; the final test database demonstrates the fully removed schema.

## Transactions, caches and retries

All supported transaction saves, header/item updates, verification, cancellation, conversion and grouped edits use `ssim_write_v1`. The database derives ownership from `auth.uid()`, serializes writes per owner with a transaction advisory lock, locks order items in ID order, rechecks fresh balances and commits the entire operation. This is proportional to the application's current size; it trades concurrent writes by one owner for deterministic allocation safety.

Request IDs persist across transport retries. Draft saves use the draft ID; repeated staging conversion returns the previously recorded delivery IDs even with a different request ID. Uncertain transport outcomes retry the same RPC/key and then tell the user to inspect persisted records before resubmitting. Failed logging does not undo a committed transaction. Old pending drafts lack `size-free-v1`, are rejected without accessing old fields, and must be regenerated and reconfirmed. Historical agent messages/tool logs are unchanged. Old print JSON tolerates its unused extra property and omits it from rendering.

Returns use linked delivered + replanted − already returned balances at the requested physical product/treatment/package and owner/customer/season, even when order remaining is zero. Five pre-existing delivery/order package mismatches were discovered; preserve those links, and handle their reconciliation separately. Explicit source IDs constrain attribution. Unknown/unlinked history follows the explicit unlinked path. Replants keep original delivery/return references and the outgoing fulfillment meaning. Neither operation reprices an old order.

Receipt ingestion currently consists of the manual form and its service boundary. Duplicate product/treatment/package keys are rejected before saving, with a database unique constraint as the final guard. Net-zero signed receipts remain legal. No unrelated import/extraction path was added.

## Recovery cases

### Contract transaction fails before commit

PostgreSQL rolls back archival, consolidation, trigger suspension, view recreation and column changes together. The separately committed phase-1 freeze remains. The synthetic suite injected a failure after consolidation/DDL and proved original rows/columns remained and the incomplete archive did not survive. It also proved signed overflow aborts. Diagnose the failed assertion, refresh discovery, fix/test the release package, and retry only the unapplied migration. Never double-sum already migrated rows. Direct re-execution fails clearly before data modification; an actual migration runner should skip already recorded versions.

### Application cutover fails before size-free writes

Keep or re-enable the database freeze:

```sql
update ssim_size_audit.release_control set frozen = true where singleton;
```

Prefer a compatible application rollback that still uses the size-free view/RPC contracts, or a forward fix. Redeploying the old app alone cannot restore its dropped columns/view fields. A full schema recovery needs reviewed dependency-order restoration using the private captured catalog plus the original repository/catalog snapshot. Do not release the freeze with an old incompatible app.

### Failure after new size-free writes exist

Freeze affected writes, identify the committed request IDs and movement links, and use a compatible app rollback or forward fix. Do not re-enable corn-size-required triggers, fabricate sizes, rematch old NULL links, restore a snapshot over new transactions, or automatically recreate old split receipts. Any historical restoration must reconcile current rows against the archive's survivor map and the new writes. A backup may be restored to a separate recovery environment for comparison/replay.

### Explicit historical provenance/split restoration

`restore-historical-splits.sql` is a separately authorized, destructive administrator recovery script, **not** a normal rollback migration. It requires the enforced freeze and exact unchanged fingerprints of both consolidated tables. It restores all original receipt/year-end rows with their original IDs, signed quantities, sizes, verification actors/times and timestamps; it restores archived sizes on retained historical rows and leaves post-cutover rows without archived facts NULL. It intentionally keeps maintenance enabled and does not resurrect the old application's view contracts or required-size triggers.

The synthetic suite rehearses this script inside an outer rollback, proves exact original full-row equality for both consolidation tables, and confirms the final no-size schema remains afterward. It also verifies refusal after receipt edits/new facts. After any real restoration, the v1 app cannot be reopened against size-split receipts: design and validate a reconciled forward migration or full compatible schema/app recovery before releasing the gate. Use `facts.original_id -> facts.survivor_id` for reconciliation; no deletion/recreation of order lines or financial reattribution is permitted.

A release-time backup's restorability, actual production deployment/asset invalidation, hosted advisor results, and production Auth/API behavior after rollout remain release-time checks; they were not simulated as proven production guarantees.
