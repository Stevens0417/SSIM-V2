-- READ ONLY. Run as the migration administrator on the explicitly verified target.
-- Store result files outside Git; they contain private owner and transaction IDs.
begin read only;
select current_database(),current_user,version(),current_setting('pgrst.db_schemas',true) as exposed_schemas;
select c.relname,c.relrowsecurity,c.relforcerowsecurity,c.relacl from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' order by c.relname;
select schemaname,tablename,policyname,roles,cmd,qual,with_check from pg_policies where schemaname='public' order by tablename,policyname;
select n.nspname,c.relname,pg_get_viewdef(c.oid,true) as definition,c.reloptions,c.relacl,pg_get_userbyid(c.relowner) as owner from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='v' order by c.relname;
select c.conrelid::regclass as source,c.confrelid::regclass as referenced,c.conname,pg_get_constraintdef(c.oid) from pg_constraint c where c.connamespace='public'::regnamespace order by 1,3;
select * from pg_indexes where schemaname='public' order by tablename,indexname;
select t.tgrelid::regclass,t.tgname,pg_get_triggerdef(t.oid) from pg_trigger t join pg_class c on c.oid=t.tgrelid where c.relnamespace='public'::regnamespace and not t.tgisinternal order by 1,2;
select p.proname,pg_get_functiondef(p.oid),p.proacl,pg_get_userbyid(p.proowner) from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and not exists(select 1 from pg_depend d where d.objid=p.oid and d.deptype='e') order by p.proname;
-- Owner/season controls use base tables, never privileged reads of auth.uid()-filtered views.
select user_id,season_year,count(*) as orders,sum(total_units) as units,sum(total_after_all_discounts) as total,sum(total_profit) as profit from orders group by 1,2 order by 1,2;
select o.user_id,o.season_year,count(*) as items,sum(i.units) as units,sum(i.line_total_after_all_discounts) as total,sum(i.total_profit) as profit from order_items i join orders o on o.id=i.order_id group by 1,2 order by 1,2;
select 'deliveries' as source,user_id,season_year,count(*) as rows,count(order_item_id) as linked,sum(units_delivered) as units from deliveries group by 2,3
union all select 'returns',user_id,season_year,count(*),count(order_item_id),sum(units_returned) from returns group by 2,3
union all select 'replants',user_id,season_year,count(*),count(order_item_id),sum(units_replanted) from replants group by 2,3 order by 1,2,3;
select h.user_id,h.season_year,count(*) as receipt_rows,sum(i.units_received) as net_units,sum(i.units_received) filter(where i.units_received>0) as gross_positive,sum(i.units_received) filter(where i.units_received<0) as signed_negative from bayer_shipment_items i join bayer_shipments h on h.id=i.shipment_id group by 1,2 order by 1,2;
select user_id,shipment_id,product_id,treatment_id,lower(coalesce(package_type,'bag')) as package_type,count(*) as sources,sum(units_received::bigint) as net_units,bool_and(is_verified) as all_verified,array_agg(id order by created_at,id) as source_ids from bayer_shipment_items group by 1,2,3,4,5 having count(*)>1 order by 1,2,3,4,5;
select user_id,season_year,product_id,treatment_id,lower(coalesce(package_type,'bag')) as package_type,count(*) as sources,bool_and(is_verified) as all_verified,count(distinct is_verified)>1 as conflict,array_agg(id order by created_at,id) as source_ids from bayer_year_end_verifications group by 1,2,3,4,5 having count(*)>1 order by 1,2,3,4,5;
select h.user_id,h.season_year,h.status,count(distinct h.id) as headers,sum(i.units_staged) as units from staged_deliveries h join staged_delivery_items i on i.staged_delivery_id=h.id group by 1,2,3 order by 1,2,3;
-- Existing linkage anomalies are reported, never automatically repaired/rematched.
with m as (
 select 'deliveries' source,user_id,customer_id,season_year,product_id,treatment_id,package_type,order_id,order_item_id from deliveries
 union all select 'returns',user_id,customer_id,season_year,product_id,treatment_id,package_type,order_id,order_item_id from returns
 union all select 'replants',user_id,customer_id,season_year,product_id,treatment_id,package_type,order_id,order_item_id from replants
)
select source,count(*) filter(where m.order_item_id is not null and (i.order_id is distinct from m.order_id or o.user_id is distinct from m.user_id or o.customer_id is distinct from m.customer_id or o.season_year is distinct from m.season_year or i.product_id is distinct from m.product_id or i.treatment_id is distinct from m.treatment_id or lower(coalesce(i.package_type,'bag')) is distinct from lower(coalesce(m.package_type,'bag')))) as linked_dimension_mismatches
from m left join order_items i on i.id=m.order_item_id left join orders o on o.id=i.order_id group by source order by source;
-- Full link/ID fingerprints (including explicit NULL links), exact stored numeric controls,
-- and owner/product/treatment/package component fingerprint.
\ir conservation.sql
-- Per-item fulfillment, independently aggregated before joining to avoid fan-out.
with d as(select order_item_id,sum(units_delivered) units from deliveries group by 1),
r as(select order_item_id,sum(units_returned) units from returns group by 1),
p as(select order_item_id,sum(units_replanted) units from replants group by 1)
select o.user_id,o.season_year,o.customer_id,o.id as order_id,i.id as order_item_id,i.units,
coalesce(d.units,0) as delivered,coalesce(r.units,0) as returned,coalesce(p.units,0) as replanted,
i.units-coalesce(d.units,0)-coalesce(p.units,0)+coalesce(r.units,0) as remaining
from order_items i join orders o on o.id=i.order_id left join d on d.order_item_id=i.id left join r on r.order_item_id=i.id left join p on p.order_item_id=i.id order by o.user_id,o.id,i.id;
commit;
