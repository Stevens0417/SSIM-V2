# Customer management by account — implementation and local validation

December 7, 2026. Base: `a5e88998b99436b199369c1557b0e5bb2f6659bf` in `Stevens0417/SSIM-V2`.

This is a review-only change. No hosted migration, merge, application deployment, production customer mutation or production Auth-user creation was performed. The branch's Vercel deployment is disabled in `vercel.json`; main's deployment configuration is unchanged.

## Findings and scope

The reviewed/current code already made `/customers` and its shared desktop/mobile navigation available to every authenticated account. There was no Adam/email/UUID administrator exception to remove. The existing “Admin” category was misleading for this ordinary account feature; it is now “Account”. The originally reported difference was not reproduced as an administrator gate. A live non-owner session was unavailable, so no deployed two-account browser result is claimed.

Read-only inspection of **StevensSeedsIMV2**, `qbjxelxzcamsnghqyxbi`, confirmed 103 customers, zero null owners and two owners. Customer RLS is enabled and forced. Its four `authenticated` policies use `user_id = auth.uid()` (UPDATE has both USING and WITH CHECK). Anonymous table privileges are absent. `trg_customers_set_user_id` assigns a null INSERT owner; no owner default is needed or changed. All six business-table customer foreign keys remain ON DELETE RESTRICT.

The confirmed functional problems were:

- A standalone global `customers_customer_name_uq` index prevented an account using a name held by another account. No dependent constraints, index consumers or `ON CONFLICT (customer_name)` consumers were found.
- Customers marked required database contact/address fields optional and could send omissions/nulls. They now use field-level required validation matching Orders quick-add. Farm/TSA remain optional and clear to null; all values are trimmed.
- Updates/deletes could report success after affecting zero visible rows. Returning `id` with `maybeSingle()` now distinguishes an affected row from a hidden/nonexistent one. Both unavailable cases have the same generic message. Linked-history deletion explains the protection without suggesting transaction deletion.
- Customer page state loaded only once. The page now waits for authentication, remounts by session user ID and ignores late reads/mutations after unmount. The authenticated main subtree also remounts when the user ID changes so customer selectors, quick-add forms and customer reports discard the previous account's state together. No global customer cache was found.

Writes use an explicit eight-field allowlist and the normal browser session. IDs, ownership and timestamps supplied by a caller are excluded. Existing RLS/ownership triggers are retained; no service-role browser access, owner selector, metadata/email authority or application administrator exception was introduced.

The migration [20261207231900_customers_account_names.sql](../../supabase/migrations/20261207231900_customers_account_names.sql) was created using Supabase CLI `migration new`. In one transaction it verifies the reviewed global object is a valid standalone exact-name unique index, creates `customers_user_id_customer_name_uq` on `(user_id, customer_name)`, then drops the global index without CASCADE. It changes no rows, columns, foreign keys, policies or grants. Five-second lock and sixty-second statement timeouts fail safely on contention. Exact/case-sensitive semantics are preserved.

No half-unit behavior, print/seed-size code, business arithmetic, order/movement write contract or report output/financial calculation was changed. AppShell's account boundary and shared customer service validation are the necessary integrations with other customer consumers.

## Report and AI audit

Inspected all 21 live views directly referencing customers, their definitions/options/effective grants, shared selectors/quick-add and AI customer lookups. The AI route passes the authenticated `anonClient` to the read/draft tools; its service client is used separately for thread ownership/telemetry, not to fetch the customer's business records.

Five customer-backed views retain explicit `auth.uid()` transaction filters rather than `security_invoker=true`. Their customer joins were inspected instead of treating that missing option as a leak. The existing `ssim_internal.validate_links()` trigger verifies customer ownership on every authenticated transaction insert/update, and the private write contract rejects bypass writes. Hosted aggregate inspection found zero cross-owner customer links in orders, delivery headers, deliveries, returns, replants and staged deliveries. Real local user-JWT direct-write and write-RPC attempts to establish foreign customer links were rejected. Both users' real report queries returned only their own customers. No policy or view repair was demonstrated necessary; none is included.

The read-only hosted security-advisor baseline returned existing advisory categories, without affected-object detail: [missing policies](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy), [security-definer views](https://supabase.com/docs/guides/database/database-linter?lint=0010_security_definer_view), [mutable search paths](https://supabase.com/docs/guides/database/database-linter?lint=0011_function_search_path_mutable), [RLS disabled](https://supabase.com/docs/guides/database/database-linter?lint=0013_rls_disabled_in_public), and [leaked-password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection). They are not a clean bill of health or a finding that this migration introduced those conditions. No unrelated security/authentication configuration was changed. The local CLI advisor transport continued requiring TLS against the isolated non-TLS container; explicit catalog checks and real authenticated authorization tests supplied the local verification below.

## Verification results

All authorization assertions use actual local GoTrue-issued user access tokens through PostgREST, with `authenticated` or `anon` database roles. No `postgres`, service-role client, mocked permission response or SQL JWT-claim simulation is used for those assertions. Privileged local SQL is confined to representative schema/fixture setup and independent row/hash checks. The historical catalog-only bootstrap is advanced through the already-shipped migrations and its customer FORCE flag is aligned with the inspected live metadata; this setup is not a proposed hosted migration.

| Area | Result |
| --- | --- |
| A/B desktop, mobile Account menu and direct `/customers` | PASS; both real local sign-ins, isolated lists/search. |
| New empty account | PASS; real third local Auth account, empty-state UI and first-customer creation. |
| Same exact customer name under A and B | PASS via REST and browser, distinct IDs/correct owners. |
| Same-owner duplicate/case semantics | PASS; friendly field error, exact duplicate blocked, differently cased name allowed. |
| Foreign reads/searches/update/delete | PASS in both directions; zero foreign rows affected and independent persisted-row verification. |
| Explicit foreign owner/ownership transfer/crafted upsert | PASS; rejected, both original owners/foreign rows preserved. |
| Hidden vs nonexistent service mutation | PASS using actual SDK/service against PostgREST; same generic outcome, no false success. Stale-row UI updates/deletes also show unavailable. |
| Own edit/trim/optional clearing | PASS; saved/reloaded owner and ID retained, optional nulls accepted. |
| Missing required fields | PASS; all six field-level browser errors before any customer POST; service and database coverage too. |
| Delete own unused vs linked customer | PASS; unused delete succeeds, linked delete blocked, all business-row fingerprints intact. |
| Anonymous/no session | PASS; UI gate and real anonymous REST CRUD/report/AI-read denial or empty result. |
| Sign out A/sign in B, delayed A GET/PATCH | PASS; real browser/API responses delayed in delivery, no A list/form/search/result/status under B. React tests additionally check direct user-ID replacement and late update/delete responses. |
| Orders quick-add and selectors | PASS; new customer receives A ownership, appears in A selector/Customers only, absent for B. No order is saved. |
| Reports and AI | PASS for 15 representative report/AI views in both directions; two actual existing AI lookup tools executed with user sessions, own rows returned/foreign match empty. No LLM request was made. |
| Migration preservation | PASS; exact row hashes/counts before/after across 12 tables, covering original customer IDs/owners/timestamps, quantities, financial values and transaction links. Tested report output also identical before/after. Policies/forced RLS/FKs unchanged. |
| Migration failure and rollback caveat | PASS; injected failure after replacement-index creation rolls back index/data changes. A later attempt to restore global uniqueness fails safely once cross-account duplicate names exist. |
| Existing/new automated checks | 120 unit tests passed, including unchanged existing financial/serialization expectations. Lint, TypeScript and the production build passed. |

Desktop/mobile lists and the six-error required-field form were visually inspected. After all browser/service checks, independent SQL fingerprints confirmed that all eleven non-customer fixture tables remained unchanged; local customer policies, forced RLS and the absent owner default match the live metadata. Evidence is in ignored `artifacts/customers-account-access/`: `api-results.json`, `service-results.json`, `browser-results.json`, `post-browser-conservation.json`, owner-specific desktop/mobile PNGs and required-field PNGs. `api-results.json` includes only synthetic fixture UUIDs/fingerprints, never access tokens. Read-only hosted schema metadata is retained separately at `/workspace/customer-access-evidence/live-schema-metadata.json`, without production customer rows.

## Reproduce locally

Requires the project's existing dependencies, Chromium/Playwright/esbuild and local Docker. Ports 55532–55535 and 3000 are dedicated to these synthetic checks. Existing release/recovery containers/files are not reused or overwritten.

```sh
bash scripts/customers/start-local.sh
python3 scripts/customers/init.py
python3 scripts/customers/validate.py
python3 scripts/customers/gateway.py
```

Keep the gateway running. In separate terminals:

```sh
node scripts/customers/dev.cjs
node scripts/customers/services.cjs
node scripts/customers/browser.cjs
npm test
npm run lint
npx tsc --noEmit
```

`init.py` deliberately resets **only** the hard-coded `ssim-customers-db` / `ssim_customers_synthetic` public test schema; it accepts no remote database URL. Run it plus API validation before rerunning the named browser fixtures. All browser network requests are restricted to localhost. Local fixture credentials are synthetic constants; token/login bodies are not retained in evidence. Stop the dev server before the production build. The production build was run with local placeholder public Supabase configuration, without deployment.

## Remaining hosted work

Follow [the rollout/rollback handoff](../05_Database/customers_account_access_rollout.md) only under separate rollout authorization. Live non-owner browser access, hosted migration execution and deployed changed-app two-account verification were not performed. This task creates no hosted users/customers or business transactions, exports no production customer rows and makes no claim of deployed two-account validation.
