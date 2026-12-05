# Seed size removal validation record

Implementation date: December 4, 2026 (America/Toronto). Repository baseline and current remote main: `45e316f05da6e741eaae9deb3b2bb2fd65d28add`. Feature branch: `codex/remove-seed-size`. The handoff commit is the validated branch HEAD reported with this package. No original migration or historical validation-audit record was rewritten.

## What actually changed

Only the dedicated local database `ssim_size_synthetic` in Docker container `ssim-size-db` received schema/data writes. PostgreSQL 17, Supabase Auth v2.187.0 and PostgREST v14.1 served real authenticated JWT/API requests. Auth is not a stub. No production rows were copied into fixtures. The actual production project `qbjxelxzcamsnghqyxbi` was used only for catalog, aggregate, relationship and advisor reads. No production DDL/DML, deployment, merge or paid resource creation occurred.

The synthetic database reached the final active schema: none of the eight size/default columns remain; six corn validation triggers and their function are gone; receipt/year-end uniqueness is size-free; the private archive remains protected; 26 affected/dependent views were deliberately rebuilt with invoker security. Request/idempotency state is internal and RLS scoped. Handwritten application types follow the repository's existing convention.

The exact forward SQL files executed successfully with `psql -v ON_ERROR_STOP=1` were:

| File | SHA-256 |
| --- | --- |
| `20261205002044_seed_size_freeze.sql` | `0fd5d61dc12643dceeed3b6f27559080c513131174baebe5d578550afa0122e1` |
| `20261205002228_seed_size_contract.sql` | `8c0a54c2b5cd3cacff2950eb268ef35ae2c42a78272ecb4d702ed918f796fc7a` |
| `20261205002247_size_free_transactions.sql` | `6a2b9e23a97105ca3bb589bc44d7d80de880871fbd0366381ec079923f7227f1` |

No hosted migration versions were applied or repaired. The final local fixture was intentionally changed further by transaction/browser tests; the private run record retains the exact before/after controls at migration time, separately from those later writes.

## Refreshed production discovery

Counts remain consistent with the supplied review snapshot; they are observations, not migration assertions:

| Control | Observed |
| --- | ---: |
| Receipt lines / normalized size-free groups | 211 / 204 |
| Signed receipts / gross positive / signed negative | 28,821 / 30,622 / -1,801 |
| Negative receipt lines | 53 |
| Year-end verification rows / normalized size-free groups | 32 / 23 |
| Orders / order items | 120 / 261 |
| Order and item units | 28,603 |
| Order and item financial total / profit | 5,469,497.85 / 537,654.64 |
| Delivery rows / linked | 384 / 175 |
| Return rows / linked | 61 / 3 |
| Replant rows / linked | 36 / 1 |
| Active staged headers / units | 7 / 1,655 |
| Receipt/header owner inconsistencies | 0 |
| Deployed Edge Functions | 0 |
| Recorded production migration entries | 9 |

One year-end row has NULL package; established normalization maps it to bag while preserving the original NULL privately. All receipt/order/movement/staged package values are bag/tote. Five linked deliveries have a pre-existing package mismatch against their linked order item; their owner/customer/season/product/treatment/order IDs agree. Returns and replants have no checked linkage mismatches. These rows are preserved, and their remediation is outside this removal. New returnability uses physically matching package facts; saved fulfillment continues to count the historical ID links.

The current deployed app commit, backup/PITR readiness and release-time writes cannot be established from repository HEAD. They remain explicit runbook checks.

## Synthetic conservation results

| Control | Before | After contract |
| --- | ---: | ---: |
| Receipt source rows | 18 | 10 |
| Signed received quantity | 1,386 | 1,386 |
| Year-end source rows | 6 | 3 |
| Orders / order items | 8 / 8 | 8 / 8 |
| Deliveries / returns / replants | 4 / 1 / 1 | 4 / 1 / 1 |
| Order and item units | 1,261 | 1,261 |
| Order and item total | 127,362.84 | 127,362.84 |
| Order and item profit | 6,306.36 | 6,306.36 |
| Delivered / returned / replanted components | 65 / 5 / 10 | 65 / 5 / 10 |
| Active staged quantity | 28 | 28 |
| Archive facts / receipt mappings / year-end mappings | — | 48 / 18 / 6 |

The contract compares complete retained-row fingerprints, including original IDs, header IDs, order links, explicit NULLs, original replant source references, stored financial fields and timestamps on unchanged transaction tables. It also compares every owner/product/treatment/package inventory component using exact numeric/database arithmetic. These checks go beyond a grand-total comparison that could conceal offsetting errors.

Receipt tests prove `32 + 70 + 60 = 162`, the separate shipment `300 + 120 = 420`, `+120 - 20 = 100`, net-zero and net-negative groups, and isolation by shipment/treatment/package/owner/season. All-verified sources with a single truthful verification event stay verified; conflicting flags or incompatible provenance require re-verification and keep all original metadata in the archive.

The inventory case proves received 162, delivered 40, replanted 10, returned 5 and active staged 17 produce physical **117** and available **100**. Tests include a staged-only key with physical zero/negative available, delivered-only keys, inactive staging exclusion, cumulative seasons, package/owner isolation and equality of wide SUM-available values after re-running refresh.

## Commands and outcomes

| Check | Actual outcome |
| --- | --- |
| Baseline `npm test` | 44 tests passed |
| Baseline lint and `npx tsc --noEmit` | Passed |
| Final `npm test` | 78 tests passed across 5 files |
| Final `python3 scripts/seed-size-removal/validate.py` | 18 database/API tests passed, plus migration/recovery prelude assertions |
| Final `npm run lint` | Passed, no ESLint warnings/errors |
| Final `npx tsc --noEmit` | Passed |
| `npm run build` with synthetic local public configuration | Passed; production bundle and route generation completed |
| Headless `node scripts/seed-size-removal/browser.cjs` | Real Auth login; eight routes at 1440px and 390px; actual corn order and delivery saves without obsolete controls; no browser page errors |
| `git diff --check` | Passed |

Unit tests render all five manual line-entry components for corn and all eight affected print/checklist components. They verify legacy JSON is tolerated without displaying its unused property, quantities remain, and table column counts align. They exercise all four draft/save types, actual corn draft resolution, explicit confirmation refusal, old pending-draft rejection, shared atomic save contracts, stable-ID grouping despite identical labels, unchanged historical financial values, duplicate receipt rejection and transport retry identity. Existing pricing/profit/discount/package/crop summary tests continue passing. React's server-rendered client-component tests emit the known `SearchableSelect` useLayoutEffect SSR warning; browser checks exercise real client effects.

Database/API tests cover early-pay/oldest-order splitting (30 + 40 for a 70-unit delivery), one request's mutable balance, concurrent over-allocation prevention, explicit foreign/mismatched ID denial, returnable balances on fully delivered orders, multi-order returns, historical unlinked/package-mismatched preservation, replant original references, atomic group edits, stable order/receipt IDs, unsafe order edit rejection, line/year-end verification invalidation, cancellation, duplicate/retried conversion, injected conversion failure, anonymous/cross-user/archive denial and read-only SQL protection.

The migration/recovery prelude proves column/view drift refusal; rollback after actual consolidation and DDL; signed integer overflow refusal; clear re-execution failure without double-archiving/summing; exact historical split/provenance restoration (including original NULL package) in a rollback-only rehearsal; and retention of the final no-size schema afterward. Recovery after later changed receipt facts is explicitly rejected. The schema bootstrap and preflight/postflight scripts were executed, not just inspected.

## Environment issues resolved and remaining limits

Initial `npm ci` could not write its default user cache; it succeeded with the task-specific `/tmp/ssim-npm-cache`. CLI 3.5.0 could not write its user configuration; the documented CLI 2.83.0 binary generated migration files after `--help` discovery. The full local Supabase image exceeded Docker VFS extraction space, so validation used a smaller isolated PostgreSQL image with real Auth/PostgREST. A transient executor disconnect recovered with files/results intact. The checked-in local setup was also tested from freshly recreated containers and a fresh database; its real Auth role configuration and schema permissions were verified by the full 18-test API suite.

During implementation, tests caught and fixed structural print alignment, identifier-based grouping, wide refresh column preservation, trigger/transaction compilation, and historical NULL-package restoration. Temporary browser selector errors and a run attempted during the synthetic freeze were test-harness/setup issues; the stable sequence validates migrations before browser writes. They are not reported as passing attempts.

A live OpenAI model conversation was not invoked: no model/API credential was configured. Draft/save tools were executed directly in unit tests, their actual schemas/prompts were updated, confirmation/version protections were tested, and authoritative saves were exercised against real Auth/PostgREST. Conversion also requires a stored current-contract preparation in the same chat before confirmation can be accepted. No tests wrote production transactions. Hosted post-release Auth/API, deployment cache/session invalidation, current backup restorability and hosted post-migration advisor results remain release-time checks.

## Read-only production advisor baseline

The current production advisors describe the existing deployment, not this undeployed branch. They report 41 [owner-security views](https://supabase.com/docs/guides/database/database-linter?lint=0010_security_definer_view), 3 [public tables without RLS](https://supabase.com/docs/guides/database/database-linter?lint=0013_rls_disabled_in_public), 11 [mutable function search paths](https://supabase.com/docs/guides/database/database-linter?lint=0011_function_search_path_mutable), and disabled [leaked-password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection). The release recreates its 26 affected views as invoker views and checks new private-schema/RPC security locally; it does not claim to repair all unrelated baseline findings.

Performance baseline: 16 [unindexed FKs](https://supabase.com/docs/guides/database/database-linter?lint=0001_unindexed_foreign_keys), 60 [RLS initplan warnings](https://supabase.com/docs/guides/database/database-linter?lint=0003_auth_rls_initplan), 32 [unused-index notices](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index), and 2 [duplicate indexes](https://supabase.com/docs/guides/database/database-linter?lint=0009_duplicate_index). Re-run hosted advisors after an approved rollout and compare against this baseline.

## Release boundary

The implementation uses the prompt's permitted enforced maintenance-window alternative, plus owner-level serialization for predictable concurrency. It preserves the newly discovered historical package exceptions rather than guessing corrections. No other intended business-grain change is introduced. The concrete remaining approval is the coordinated production migration/application release described in [the runbook](../05_Database/seed_size_removal_runbook.md); destructive recovery remains separately authorized.
