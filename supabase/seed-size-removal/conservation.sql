-- Read-only: administrative base-table controls, NOT auth.uid()-filtered views.
with movement_links as (
 select 'deliveries' as source, id, to_jsonb(d) - 'seed_size' as facts from public.deliveries d
 union all select 'returns',id,to_jsonb(r)-'seed_size' from public.returns r
 union all select 'replants',id,to_jsonb(r)-'seed_size' from public.replants r
), controls as (
 select 'orders' as source,count(*) as rows,md5(coalesce(string_agg((to_jsonb(o))::text,'' order by id),'')) as fingerprint from public.orders o
 union all select 'order_items',count(*),md5(coalesce(string_agg((to_jsonb(i)-'seed_size')::text,'' order by id),'')) from public.order_items i
 union all select source,count(*),md5(coalesce(string_agg(facts::text,'' order by id),'')) from movement_links group by source
 union all select 'delivery_headers',count(*),md5(coalesce(string_agg(to_jsonb(h)::text,'' order by id),'')) from public.delivery_headers h
 union all select 'staged_deliveries',count(*),md5(coalesce(string_agg(to_jsonb(h)::text,'' order by id),'')) from public.staged_deliveries h
 union all select 'staged_delivery_items',count(*),md5(coalesce(string_agg((to_jsonb(i)-'seed_size')::text,'' order by id),'')) from public.staged_delivery_items i
 union all select 'pricing',count(*),md5(coalesce(string_agg(to_jsonb(p)::text,'' order by id),'')) from public.pricing p
), components as (
 select user_id,product_id,treatment_id,lower(coalesce(package_type,'bag')) as package_type,'received' as component,sum(units_received)::numeric as units from public.bayer_shipment_items group by 1,2,3,4
 union all select user_id,product_id,treatment_id,lower(coalesce(package_type,'bag')),'delivered',sum(units_delivered)::numeric from public.deliveries group by 1,2,3,4
 union all select user_id,product_id,treatment_id,lower(coalesce(package_type,'bag')),'returned',sum(units_returned)::numeric from public.returns group by 1,2,3,4
 union all select user_id,product_id,treatment_id,lower(coalesce(package_type,'bag')),'replanted',sum(units_replanted)::numeric from public.replants group by 1,2,3,4
 union all select h.user_id,i.product_id,i.treatment_id,lower(coalesce(i.package_type,'bag')),'staged',sum(i.units_staged)::numeric from public.staged_deliveries h join public.staged_delivery_items i on i.staged_delivery_id=h.id where h.status='in_progress' group by 1,2,3,4
) select jsonb_build_object(
 'controls',(select jsonb_agg(to_jsonb(c) order by source) from controls c),
 'inventory_components', (select md5(coalesce(string_agg(to_jsonb(c)::text,'' order by user_id,product_id,treatment_id,package_type,component),'')) from components c),
 'inventory_component_totals',(select jsonb_object_agg(component,units) from(select component,sum(units) units from components group by component)c),
 'financial',(select jsonb_build_object('order_total',sum(total_after_all_discounts),'order_profit',sum(total_profit),'order_units',sum(total_units)) from public.orders),
 'item_financial',(select jsonb_build_object('item_total',sum(line_total_after_all_discounts),'item_profit',sum(total_profit),'item_units',sum(units)) from public.order_items),
 'receipt_groups',(select count(*) from(select shipment_id,product_id,treatment_id,lower(coalesce(package_type,'bag')) from public.bayer_shipment_items group by 1,2,3,4) g)
) as conservation;
