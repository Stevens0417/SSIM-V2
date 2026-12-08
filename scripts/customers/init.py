"""Prepare representative current schema using catalog-only bootstrap; no production rows."""
from common import ROOT, DB, sql, apply, login

assert sql('select current_database()') == DB
a, _ = login('a')
b, _ = login('b')
sql('drop schema if exists ssim_internal cascade; drop schema if exists ssim_size_audit cascade; drop schema public cascade; create schema public; grant usage on schema public to anon,authenticated,service_role;')
apply(ROOT / 'supabase/seed-size-removal/bootstrap.sql')
apply(ROOT / 'supabase/seed-size-removal/auth-functions.sql')
apply(ROOT / 'supabase/seed-size-removal/preflight.sql')
for suffix in ['seed_size_freeze', 'seed_size_contract', 'size_free_transactions', 'customer_report_display_fixes']:
    apply(next((ROOT / 'supabase/migrations').glob('*_' + suffix + '.sql')))
# The historical catalog bootstrap predates the live FORCE flag. Match today's
# inspected customer table; this is local fixture setup, not a hosted repair.
sql("alter table public.customers force row level security; notify pgrst, 'reload schema'")
print('Prepared current representative schema in isolated customer-test database; two real synthetic Auth users available.')
