# Customer account access: hosted rollout and rollback handoff

This PR is implementation/local-validation only. **Do not merge, deploy or apply this migration under the implementation request.** No production customer export/full database dump is required for this index-only change.

## Rollout, after separate authorization

1. Verify the Supabase connection is **StevensSeedsIMV2**, project **`qbjxelxzcamsnghqyxbi`**, not Stevens Analytics/personal finances. Refresh current main/PR head, customer table/index/trigger definitions, dependencies, grants and policies. Confirm the global object is a standalone valid unique `customers_customer_name_uq` index on `customer_name`, with no referencing unique constraint or `ON CONFLICT (customer_name)` consumer. Confirm all owners remain non-null and RLS remains enabled/forced with the four owner-only `authenticated` policies. Adam receives the same policies as every other account. Do not replay historical `0013_user_rls.sql` or replace existing policies/defaults wholesale.
2. Record aggregate customer/business-table counts and row fingerprints plus report totals/links in a coordinated quiescent window so concurrent user changes cannot be mistaken for migration effects. Baseline at implementation review: 103 customers, zero unowned, two owners; refresh it rather than assuming those numbers still hold. Preserve all existing customer IDs, owner values, financial records and RESTRICT foreign keys.
3. Apply **only** the reviewed [20261207231900_customers_account_names.sql](../../supabase/migrations/20261207231900_customers_account_names.sql) through the normal migration workflow. Its exact DDL creates `customers_user_id_customer_name_uq ON public.customers (user_id, customer_name)` before dropping `public.customers_customer_name_uq` in the same transaction, after checking the reviewed object shape. It also sets bounded timeouts and notifies PostgREST. It contains no row mutations or RLS/grant/view changes. If its drift/lock guards fail, leave the existing protection intact, inspect and reschedule/review; do not bypass them or use CASCADE.
4. Verify the owner-scoped unique index is valid, global index absent, and the table's rows/fingerprints, IDs, owners, financial totals and links remain unchanged. Verify policies, grants, forced RLS and ownership trigger are unchanged. Repeat normal-user checks for same-owner duplicate rejection, different-owner same-name creation and forbidden foreign mutations using separately authorized synthetic fixtures. No policy/view repair was needed in the tested schema, so that step is omitted. Schema drift or a newly demonstrated isolation failure requires a separately reviewed correction.
5. Merge/deploy the reviewed application change **after** the migration. The UI and existing Orders quick-add use the normal authenticated client; there is no owner-account exception. `vercel.json` disables only the review branch's automatic deployments, not main. Verify the final merged commit, READY production deployment and canonical site alias.
6. With separately authorized, clearly labelled synthetic records, verify signed-in owner and non-owner desktop/mobile/direct-URL Customers workflows, blank/new account, required validation, optional clearing, duplicate handling, generic unavailable mutation errors, linked-history protection, same-browser account switches and Orders quick-add/report/AI isolation. Do not change production financial transactions as a shortcut. Record anything unavailable rather than claiming a deployed two-account pass.

No extra migration, half-unit release, customer redistribution, historical repair, authentication-rule change or view rebuild is included. Customer selectors/reports reset on session-ID changes; their output columns and financial calculations remain unchanged.

## Rollback

Prefer reverting the application commit while retaining the backward-compatible owner-scoped index. RLS and customer ownership must remain owner-only. Existing customer IDs/data/links need no restoration.

Restoring global name uniqueness is **not automatically reversible** once two accounts have used the same exact name. Check this without exporting customer details:

```sql
select count(*) as duplicate_name_groups
from (
  select customer_name
  from public.customers
  group by customer_name
  having count(*) > 1
) duplicates;
```

If nonzero, leave owner-scoped protection in place and obtain a separate product/data decision. Never automatically delete, rename, merge or reassign customers to force a rollback. The local test demonstrates that an attempted global unique-index creation then fails while retaining all rows.

Only if there are no global exact-name duplicates and a separately approved rollback requires the old restriction, use a bounded transaction/write-coordination window to create and validate the global unique index **before** dropping the owner-scoped one. A creation failure must roll back the whole attempt; never remove the owner-scoped protection first. This SQL is a handoff, not an executed or automatically scheduled rollback:

```sql
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
lock table public.customers in share mode;
create unique index customers_customer_name_uq on public.customers (customer_name);
drop index public.customers_user_id_customer_name_uq;
notify pgrst, 'reload schema';
commit;
```

Verify counts/fingerprints, ownership, links, forced RLS/grants and normal-user behavior afterward. Do not weaken ownership to resolve a rollback conflict.
