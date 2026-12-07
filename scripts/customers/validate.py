"""Real GoTrue sign-ins and PostgREST user-JWT tests, never service-role assertions."""
import json, time
from common import ROOT, DB, sql, apply, login, request, row, uid, lit, persist
from fixtures import fixtures, fingerprint

assert sql('select current_database()') == DB
a, ta = login('a')
b, tb = login('b')
checks = []

def passed(name):
    checks.append(name)

def create(name, token, **extra):
    status, result = request('/customers', row(name, **extra), token, 'POST', headers={'Prefer': 'return=representation'})
    assert status == 201, (status, result)
    assert len(result) == 1
    return result[0]

for token in [ta, tb]:
    assert request('/customers', token=token) == (200, [])
passed('new authenticated accounts start empty')
ca = create('A Private Farm', ta, farm_name='A Private Details', tsa_number='A-SYNTHETIC')
cb = create('B Private Farm', tb, farm_name='B Private Details', tsa_number='B-SYNTHETIC')
assert ca['user_id'] == a and cb['user_id'] == b
fixtures(a, b, ca['id'], cb['id'])

# Privileged SQL only sets up fixtures and reads independent persisted fingerprints.
before = fingerprint()
policies_before = sql("select json_agg(p order by policyname) from (select policyname,roles,cmd,qual,with_check from pg_policies where schemaname='public' and tablename='customers') p")
views = ['v_customer_adjustment_report_orders', 'v_customer_adjustment_report_deliveries', 'v_customer_adjustment_report_returns', 'v_customer_adjustment_report_replants', 'v_customer_adjustment_report_summary', 'v_customer_adjustment_report_packaging', 'v_customer_adjustment_report_packaging_detail', 'v_year_end_adjustments', 'v_crop_customer_movement_summary', 'v_delivery_headers_this_season', 'v_agent_customer_current_season_orders', 'v_agent_customer_deliveries', 'v_agent_customer_returns', 'v_agent_customer_replants', 'v_delivery_customer_order_status']
view_rows = {}
for view in views:
    view_rows[view] = {}
    for owner, token, own, other in [(a, ta, ca, cb), (b, tb, cb, ca)]:
        status, records = request('/' + view, token=token)
        assert status == 200, (view, status, records)
        encoded = json.dumps(records)
        assert other['id'] not in encoded and other['customer_name'] not in encoded and other['farm_name'] not in encoded, view
        assert records, (view, 'Expected representative owner records')
        if any('customer_id' in record for record in records):
            assert all(record.get('customer_id') == own['id'] for record in records)
        view_rows[view][owner] = records
        status, foreign = request('/' + view + '?customer_id=eq.' + other['id'], token=token) if 'customer_id' in records[0] else (200, [])
        assert status == 200 and not foreign
passed('customer reports and AI views isolate both user JWTs before migration')

# The old standalone global index demonstrably blocks a private-name collision.
status, failure = request('/customers', row(cb['customer_name']), ta, 'POST')
assert status == 409 and failure['code'] == '23505'
passed('reproduced global name restriction')

migration = next((ROOT / 'supabase/migrations').glob('*_customers_account_names.sql'))
injected = migration.read_text().replace('drop index public.customers_customer_name_uq;', "do $$ begin raise exception 'Synthetic failure after replacement index creation'; end $$; drop index public.customers_customer_name_uq;")
failure = sql(injected, check=False)
assert failure.returncode != 0 and 'Synthetic failure after replacement' in failure.stderr
assert sql("select to_regclass('public.customers_customer_name_uq') is not null and to_regclass('public.customers_user_id_customer_name_uq') is null") == 't'
assert before == fingerprint()
passed('injected mid-migration failure rolls back both index and row state atomically')
apply(migration)
after = fingerprint()
assert before == after
assert policies_before == sql("select json_agg(p order by policyname) from (select policyname,roles,cmd,qual,with_check from pg_policies where schemaname='public' and tablename='customers') p")
assert sql("select relrowsecurity and relforcerowsecurity from pg_class where oid='public.customers'::regclass") == 't'
assert sql("select count(*) from pg_constraint where confrelid='public.customers'::regclass and confdeltype='r'") == '6'
assert sql("select to_regclass('public.customers_customer_name_uq') is null") == 't'
assert sql("select pg_get_indexdef('public.customers_user_id_customer_name_uq'::regclass)").endswith('(user_id, customer_name)')
passed('migration preserves every synthetic row, ID, owner, financial value and link; RLS/policies/FKs unchanged')
for view, owners in view_rows.items():
    for owner, token in [(a, ta), (b, tb)]:
        assert request('/' + view, token=token) == (200, owners[owner]), view
passed('all tested report/AI rows and financial outputs unchanged by migration')

shared_a = create('Isolation Test Farm', ta)
shared_b = create('Isolation Test Farm', tb)
assert shared_a['id'] != shared_b['id'] and shared_a['user_id'] == a and shared_b['user_id'] == b
status, failure = request('/customers', row('Isolation Test Farm'), ta, 'POST')
assert status == 409 and failure['code'] == '23505'
create('isolation test farm', ta)  # Existing exact/case-sensitive semantics retained.
passed('cross-account same names succeed; same-owner exact duplicate rejected; case semantics unchanged')
rollback_before = fingerprint()
rollback = sql('begin; create unique index synthetic_rollback_global_name_uq on public.customers(customer_name); rollback;', check=False)
assert rollback.returncode != 0 and 'duplicate' in rollback.stderr
assert rollback_before == fingerprint()
passed('global-uniqueness rollback correctly fails with cross-account duplicate names and leaves data untouched')

for owner, token, own, foreign in [(a, ta, ca, cb), (b, tb, cb, ca)]:
    foreign_before = sql('select to_jsonb(c) from public.customers c where id=' + lit(foreign['id']))
    for suffix in ['?id=eq.' + foreign['id'], '?customer_name=ilike.*' + foreign['customer_name'].split()[0] + '%20Private*']:
        assert request('/customers' + suffix, token=token) == (200, [])
    for method, payload in [('PATCH', {'customer_name': 'FORBIDDEN'}), ('DELETE', None)]:
        assert request('/customers?id=eq.' + foreign['id'], payload, token, method, headers={'Prefer': 'return=representation'}) == (200, [])
        assert request('/customers?id=eq.' + uid(999999), payload, token, method, headers={'Prefer': 'return=representation'}) == (200, [])
    status, _ = request('/customers', row('Forged Owner', user_id=foreign['user_id']), token, 'POST')
    assert status in [401, 403]
    status, _ = request('/customers?id=eq.' + own['id'], {'user_id': foreign['user_id']}, token, 'PATCH')
    assert status in [401, 403]
    status, _ = request('/customers?on_conflict=id', {**row('FORBIDDEN UPSERT'), 'id': foreign['id'], 'user_id': owner}, token, 'POST', headers={'Prefer': 'resolution=merge-duplicates,return=representation'})
    assert status >= 400
    assert foreign_before == sql('select to_jsonb(c) from public.customers c where id=' + lit(foreign['id']))
    assert sql('select user_id from public.customers where id=' + lit(own['id'])) == owner
passed('bidirectional foreign reads/search/update/delete/forged insert/ownership transfer/upsert denied with persisted rows unchanged')

# No user can establish a cross-owner link into the non-invoker report joins.
for token, foreign in [(ta, cb), (tb, ca)]:
    for table, payload in [
        ('orders', dict(order_date='2026-12-07', season_year=2027, customer_id=foreign['id'])),
        ('delivery_headers', dict(delivery_date='2026-12-07', season_year=2027, customer_id=foreign['id'])),
        ('deliveries', dict(delivery_date='2026-12-07', season_year=2027, customer_id=foreign['id'], product_id=uid(101), treatment_id=uid(201), package_type='bag', units_delivered=1)),
    ]:
        status, _ = request('/' + table, payload, token, 'POST')
        assert status >= 400
    status, _ = request('/rpc/ssim_write_v1', dict(p_operation='save_order', p_payload=dict(header=dict(order_date='2026-12-07', season_year=2027, customer_id=foreign['id']), items=[dict(product_id=uid(101), treatment_id=uid(201), package_type='bag', units=1, retail_price_per_unit=443)]), p_request_id=uid(20001 if token == ta else 20002)), token, 'POST')
    assert status >= 400
passed('crafted direct and write-RPC cross-owner customer links rejected; no report-view repair demonstrated necessary')

business_before = fingerprint()
status, _ = request('/customers?id=eq.' + ca['id'], {'farm_name': None, 'tsa_number': None, 'city': 'Updated Testville'}, ta, 'PATCH', headers={'Prefer': 'return=representation'})
assert status == 200
status, updated = request('/customers?id=eq.' + ca['id'], token=ta)
assert status == 200 and updated[0]['id'] == ca['id'] and updated[0]['user_id'] == a
assert updated[0]['farm_name'] is None and updated[0]['tsa_number'] is None and updated[0]['city'] == 'Updated Testville'
for key in ['customer_name', 'phone_number', 'address', 'city', 'province', 'postal_code']:
    payload = row('Missing Required ' + key)
    payload.pop(key)
    status, _ = request('/customers', payload, ta, 'POST')
    assert status >= 400
status, failure = request('/customers?id=eq.' + ca['id'], token=ta, method='DELETE')
assert status == 409 and failure['code'] == '23503'
for table, result in fingerprint().items():
    if table != 'customers': assert result == business_before[table]
passed('own edit/optional clearing succeeds; required NOT NULL fields and linked-history delete protection preserved')

disposable = create('Unused Synthetic Customer', ta)
status, removed = request('/customers?id=eq.' + disposable['id'], token=ta, method='DELETE', headers={'Prefer': 'return=representation'})
assert status == 200 and removed[0]['id'] == disposable['id']
assert request('/customers?id=eq.' + disposable['id'], token=ta) == (200, [])
assert request('/customers?id=eq.' + cb['id'], token=tb)[1][0]['customer_name'] == cb['customer_name']
passed('own unused delete succeeds and B stays intact')

for method, payload in [('GET', None), ('POST', row('Anonymous')), ('PATCH', {'customer_name': 'Anonymous'}), ('DELETE', None)]:
    status, result = request('/customers', payload, method=method)
    assert status in [401, 403]
for view in views:
    status, result = request('/' + view)
    assert status in [401, 403] or (status == 200 and result == [])
passed('unauthenticated table CRUD and report/AI reads expose no customer data')

persist('api-results.json', dict(passed=True, assertions_use='real local GoTrue access tokens through PostgREST authenticated/anon roles', role_simulation=False, production_requests=0, checks=checks, before_migration=before, after_migration=after, fixture_ids=dict(user_a=a, user_b=b, customer_a=ca['id'], customer_b=cb['id']), reports_tested=views))
print('PASS:', len(checks), 'real Auth/PostgREST customer-isolation groups; migration conservation and report/AI checks passed.')
