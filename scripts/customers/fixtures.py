"""Privileged setup is separate from all user-JWT authorization assertions."""
from common import sql, lit, uid

def fixtures(a, b, customer_a, customer_b):
    statements = []

    def insert(table, **values):
        columns = ','.join(values)
        data = ','.join('null' if value is None else lit(value) for value in values.values())
        statements.append(f'insert into public.{table}({columns}) values({data});')

    insert('products', id=uid(101), product_name='Synthetic Corn', crop='corn', chu=3025, seed_trait='TEST')
    insert('products', id=uid(102), product_name='Synthetic Pallet', crop='packaging', chu=0, seed_trait='TEST')
    insert('treatments', id=uid(201), treatment_name='SYNTHETIC')
    insert('pricing', id=uid(301), product_id=uid(101), treatment_id=uid(201), pricing_year=2027, season_year=2027, retail_price='443.00')
    for number, owner, customer in [(1, a, customer_a), (2, b, customer_b)]:
        insert('orders', id=uid(400+number), user_id=owner, customer_id=customer, order_date='2026-12-07', season_year=2027, total_units=55, subtotal_before_discounts='24365.00', total_after_all_discounts='22000.55', total_profit='1000.25')
        insert('order_items', id=uid(500+number), user_id=owner, order_id=uid(400+number), product_id=uid(101), treatment_id=uid(201), package_type='bag', units=55, retail_price_per_unit='443.00', line_subtotal_before_discounts='24365.00', line_total_after_all_discounts='22000.55', total_profit='1000.25')
        insert('delivery_headers', id=uid(600+number), user_id=owner, customer_id=customer, delivery_date='2026-12-07', season_year=2027)
        common = dict(user_id=owner, customer_id=customer, season_year=2027, product_id=uid(101), treatment_id=uid(201), package_type='bag', order_id=uid(400+number), order_item_id=uid(500+number))
        insert('deliveries', id=uid(700+number), delivery_date='2026-12-07', units_delivered=10, delivery_header_id=uid(600+number), **common)
        insert('returns', id=uid(800+number), return_date='2026-12-07', units_returned=1, **common)
        insert('replants', id=uid(900+number), replant_date='2026-12-07', units_replanted=2, original_delivery_id=uid(700+number), original_return_id=uid(800+number), **common)
        insert('deliveries', id=uid(1000+number), user_id=owner, customer_id=customer, season_year=2027, product_id=uid(102), treatment_id=uid(201), package_type='bag', delivery_date='2026-12-07', units_delivered=1)
        insert('staged_deliveries', id=uid(1100+number), user_id=owner, customer_id=customer, season_year=2027, staged_date='2026-12-07', status='in_progress')
    sql('\n'.join(statements))

def fingerprint():
    tables = ['customers', 'orders', 'order_items', 'delivery_headers', 'deliveries', 'returns', 'replants', 'staged_deliveries', 'staged_delivery_items', 'products', 'treatments', 'pricing']
    import json
    return {table: json.loads(sql(f"select json_build_object('rows',count(*),'hash',md5(coalesce(string_agg(to_jsonb(t)::text,',' order by id),''))) from public.{table} t")) for table in tables}
