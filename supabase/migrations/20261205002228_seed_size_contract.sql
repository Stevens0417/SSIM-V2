-- Phase 2: run ONLY while Phase 1 remains frozen. Transaction aborts on any drift/assertion.
begin;
set local search_path=public,pg_catalog;
set local lock_timeout='10s';
do $$ begin
 if not (select frozen from ssim_size_audit.release_control where singleton) then raise exception 'Write freeze required'; end if;
end $$;
lock table public.products, public.order_items, public.deliveries, public.returns, public.replants, public.bayer_shipment_items, public.bayer_year_end_verifications, public.staged_delivery_items, public.orders, public.delivery_headers, public.bayer_shipments, public.staged_deliveries, public.pricing in access exclusive mode;
-- Exact base-column identity, including numeric precision. New legitimate schema needs review.
do $$ begin
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.products'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "product_name", "type": "text", "notnull": true}, {"name": "crop", "type": "text", "notnull": true}, {"name": "chu", "type": "integer", "notnull": true}, {"name": "seed_trait", "type": "text", "notnull": true}, {"name": "seed_size_default", "type": "text", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}]'::jsonb then raise exception 'Column schema drift: products'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.order_items'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "order_id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": true}, {"name": "units", "type": "integer", "notnull": true}, {"name": "retail_price_per_unit", "type": "numeric(12,2)", "notnull": true}, {"name": "tote_bulk_discount_per_unit", "type": "numeric(12,2)", "notnull": true}, {"name": "line_subtotal_before_discounts", "type": "numeric(12,2)", "notnull": true}, {"name": "brand_grower_discount_amount", "type": "numeric(12,2)", "notnull": true}, {"name": "tote_bulk_discount_amount", "type": "numeric(12,2)", "notnull": true}, {"name": "line_total_after_discounts_before_early_pay", "type": "numeric(12,2)", "notnull": true}, {"name": "early_pay_discount_amount", "type": "numeric(12,2)", "notnull": true}, {"name": "line_total_after_all_discounts", "type": "numeric(12,2)", "notnull": true}, {"name": "break_even_price_per_unit", "type": "numeric(12,2)", "notnull": true}, {"name": "profit_per_unit", "type": "numeric(12,2)", "notnull": true}, {"name": "total_profit", "type": "numeric(12,2)", "notnull": true}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}]'::jsonb then raise exception 'Column schema drift: order_items'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.deliveries'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "delivery_date", "type": "date", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "customer_id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "units_delivered", "type": "integer", "notnull": true}, {"name": "order_id", "type": "uuid", "notnull": false}, {"name": "order_item_id", "type": "uuid", "notnull": false}, {"name": "notes", "type": "text", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": true}, {"name": "delivery_header_id", "type": "uuid", "notnull": false}]'::jsonb then raise exception 'Column schema drift: deliveries'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.returns'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "return_date", "type": "date", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "customer_id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "units_returned", "type": "integer", "notnull": true}, {"name": "order_id", "type": "uuid", "notnull": false}, {"name": "order_item_id", "type": "uuid", "notnull": false}, {"name": "notes", "type": "text", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": true}]'::jsonb then raise exception 'Column schema drift: returns'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.replants'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "replant_date", "type": "date", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "customer_id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "units_replanted", "type": "integer", "notnull": true}, {"name": "order_id", "type": "uuid", "notnull": false}, {"name": "order_item_id", "type": "uuid", "notnull": false}, {"name": "original_delivery_id", "type": "uuid", "notnull": false}, {"name": "original_return_id", "type": "uuid", "notnull": false}, {"name": "replant_reason", "type": "text", "notnull": false}, {"name": "notes", "type": "text", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": true}]'::jsonb then raise exception 'Column schema drift: replants'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.bayer_shipment_items'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "shipment_id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "units_received", "type": "integer", "notnull": true}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "is_verified", "type": "boolean", "notnull": true}, {"name": "verified_at", "type": "timestamp with time zone", "notnull": false}, {"name": "verified_by", "type": "uuid", "notnull": false}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": true}]'::jsonb then raise exception 'Column schema drift: bayer_shipment_items'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.bayer_year_end_verifications'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "is_verified", "type": "boolean", "notnull": true}, {"name": "verified_at", "type": "timestamp with time zone", "notnull": false}, {"name": "verified_by", "type": "uuid", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": false}]'::jsonb then raise exception 'Column schema drift: bayer_year_end_verifications'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.staged_delivery_items'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "staged_delivery_id", "type": "uuid", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "seed_size", "type": "text", "notnull": false}, {"name": "package_type", "type": "text", "notnull": true}, {"name": "units_staged", "type": "integer", "notnull": true}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}]'::jsonb then raise exception 'Column schema drift: staged_delivery_items'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.orders'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "order_date", "type": "date", "notnull": true}, {"name": "customer_id", "type": "uuid", "notnull": true}, {"name": "brand_grower_pct", "type": "numeric(6,3)", "notnull": true}, {"name": "early_pay_pct", "type": "numeric(6,3)", "notnull": true}, {"name": "subtotal_before_discounts", "type": "numeric(12,2)", "notnull": true}, {"name": "brand_grower_discount_total", "type": "numeric(12,2)", "notnull": true}, {"name": "tote_bulk_discount_total", "type": "numeric(12,2)", "notnull": true}, {"name": "subtotal_after_discounts_before_early_pay", "type": "numeric(12,2)", "notnull": true}, {"name": "early_pay_discount_total", "type": "numeric(12,2)", "notnull": true}, {"name": "total_after_all_discounts", "type": "numeric(12,2)", "notnull": true}, {"name": "total_profit", "type": "numeric(12,2)", "notnull": true}, {"name": "avg_profit_per_unit", "type": "numeric(12,4)", "notnull": true}, {"name": "total_units", "type": "integer", "notnull": true}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "notes", "type": "text", "notnull": false}]'::jsonb then raise exception 'Column schema drift: orders'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.delivery_headers'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "customer_id", "type": "uuid", "notnull": true}, {"name": "delivery_date", "type": "date", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "notes", "type": "text", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}]'::jsonb then raise exception 'Column schema drift: delivery_headers'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.bayer_shipments'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "shipment_date", "type": "date", "notnull": true}, {"name": "shipment_number", "type": "text", "notnull": true}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}]'::jsonb then raise exception 'Column schema drift: bayer_shipments'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.staged_deliveries'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "user_id", "type": "uuid", "notnull": true}, {"name": "customer_id", "type": "uuid", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}, {"name": "staged_date", "type": "date", "notnull": true}, {"name": "notes", "type": "text", "notnull": false}, {"name": "status", "type": "text", "notnull": true}, {"name": "converted_at", "type": "timestamp with time zone", "notnull": false}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}]'::jsonb then raise exception 'Column schema drift: staged_deliveries'; end if;
 if (select jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notnull',a.attnotnull) order by a.attnum) from pg_attribute a where a.attrelid='public.pricing'::regclass and a.attnum>0 and not a.attisdropped) <> '[{"name": "id", "type": "uuid", "notnull": true}, {"name": "product_id", "type": "uuid", "notnull": true}, {"name": "treatment_id", "type": "uuid", "notnull": true}, {"name": "pricing_year", "type": "integer", "notnull": true}, {"name": "retail_price", "type": "numeric(12,2)", "notnull": true}, {"name": "created_at", "type": "timestamp with time zone", "notnull": true}, {"name": "updated_at", "type": "timestamp with time zone", "notnull": true}, {"name": "season_year", "type": "integer", "notnull": true}]'::jsonb then raise exception 'Column schema drift: pricing'; end if;
end $$;
create table ssim_size_audit.runs (run_id text primary key, started_at timestamptz not null default now(), schema_before jsonb not null, controls_before jsonb not null, controls_after jsonb, post_consolidation_fingerprints jsonb);
create table ssim_size_audit.facts (run_id text not null references ssim_size_audit.runs, source_schema text not null default 'public', source_table text not null, original_id uuid not null, owner_id uuid, original_value text, captured_at timestamptz not null default now(), original_row jsonb, survivor_id uuid, primary key(run_id,source_table,original_id));
alter table ssim_size_audit.runs enable row level security;
alter table ssim_size_audit.facts enable row level security;
revoke all on all tables in schema ssim_size_audit from public,anon,authenticated,service_role;
insert into ssim_size_audit.runs(run_id,schema_before,controls_before) select 'seed-size-v1', jsonb_build_object('views',(select jsonb_agg(jsonb_build_object('name',c.relname,'definition',pg_get_viewdef(c.oid,true),'owner',pg_get_userbyid(c.relowner),'options',c.reloptions,'acl',c.relacl)) from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='v'),'indexes',(select jsonb_agg(to_jsonb(i)) from pg_indexes i where schemaname='public'),'table_security',(select jsonb_agg(jsonb_build_object('name',relname,'owner',pg_get_userbyid(relowner),'rls',relrowsecurity,'force_rls',relforcerowsecurity,'acl',relacl)) from pg_class where relnamespace='public'::regnamespace and relkind='r'),'grants',(select jsonb_agg(to_jsonb(g)) from information_schema.role_table_grants g where table_schema='public'),'constraints',(select jsonb_agg(jsonb_build_object('table',conrelid::regclass::text,'name',conname,'definition',pg_get_constraintdef(oid))) from pg_constraint where connamespace='public'::regnamespace),'policies',(select jsonb_agg(to_jsonb(p)) from pg_policies p where schemaname='public'),'triggers',(select jsonb_agg(pg_get_triggerdef(t.oid)) from pg_trigger t join pg_class c on c.oid=t.tgrelid where c.relnamespace='public'::regnamespace and not t.tgisinternal),'functions',(select jsonb_agg(pg_get_functiondef(p.oid)) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('validate_required_seed_size_for_corn','refresh_on_hand_inventory_wide_view'))),conservation from (with movement_links as (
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
) as conservation) b;
do $$ begin
 if md5(pg_get_viewdef('public.v_delivery_customer_order_status'::regclass,true)) <> '0109d09123693411ad2345c2aa426e0f' then raise exception 'View drift: v_delivery_customer_order_status'; end if;
 if md5(pg_get_viewdef('public.v_bayer_shipments'::regclass,true)) <> '8b2a71bba0faa69184df599ee38ed323' then raise exception 'View drift: v_bayer_shipments'; end if;
 if md5(pg_get_viewdef('public.v_bayer_year_end_totals'::regclass,true)) <> '61e90d5969e7fbdc49186b038b078757' then raise exception 'View drift: v_bayer_year_end_totals'; end if;
 if md5(pg_get_viewdef('public.v_returns_this_season'::regclass,true)) <> '97d0b9815f76c45aa0cf529fcfcb26d7' then raise exception 'View drift: v_returns_this_season'; end if;
 if md5(pg_get_viewdef('public.v_replants_this_season'::regclass,true)) <> 'd0603ecfb086e087ec3dac66f60b9c20' then raise exception 'View drift: v_replants_this_season'; end if;
 if md5(pg_get_viewdef('public.v_agent_bayer_shipments'::regclass,true)) <> 'f00dfa598f40449d0e3c56f319157d51' then raise exception 'View drift: v_agent_bayer_shipments'; end if;
 if md5(pg_get_viewdef('public.v_agent_customer_orders'::regclass,true)) <> '6a71eb5a1452acf6b986049b019efa3f' then raise exception 'View drift: v_agent_customer_orders'; end if;
 if md5(pg_get_viewdef('public.v_agent_order_fulfillment'::regclass,true)) <> '1488df8896e4827e75d449d2ef48fc4c' then raise exception 'View drift: v_agent_order_fulfillment'; end if;
 if md5(pg_get_viewdef('public.v_agent_customer_deliveries'::regclass,true)) <> 'd71b340a5d72dd13e285d9162627cb57' then raise exception 'View drift: v_agent_customer_deliveries'; end if;
 if md5(pg_get_viewdef('public.v_agent_customer_returns'::regclass,true)) <> 'd11963aee34eb8efb33daede56f9209f' then raise exception 'View drift: v_agent_customer_returns'; end if;
 if md5(pg_get_viewdef('public.v_agent_customer_replants'::regclass,true)) <> 'acdae2d10fb293e0f0dcae46a589cd32' then raise exception 'View drift: v_agent_customer_replants'; end if;
 if md5(pg_get_viewdef('public.v_staged_deliveries'::regclass,true)) <> '7570f137454ee4f4b2238d698ba78c54' then raise exception 'View drift: v_staged_deliveries'; end if;
 if md5(pg_get_viewdef('public.v_staged_inventory_by_item'::regclass,true)) <> '25a90d3e91a19e23f7ab91e7886ff9cb' then raise exception 'View drift: v_staged_inventory_by_item'; end if;
 if md5(pg_get_viewdef('public.v_agent_customer_current_season_orders'::regclass,true)) <> '30584a8c96853c29a873a42d022ee58d' then raise exception 'View drift: v_agent_customer_current_season_orders'; end if;
 if md5(pg_get_viewdef('public.v_order_items_this_season'::regclass,true)) <> '6f901c5b46599b356bb10dce98b0f99c' then raise exception 'View drift: v_order_items_this_season'; end if;
 if md5(pg_get_viewdef('public.v_customer_adjustment_report_deliveries'::regclass,true)) <> '12b3d278af95c00f26e40b4036a5aa6a' then raise exception 'View drift: v_customer_adjustment_report_deliveries'; end if;
 if md5(pg_get_viewdef('public.v_agent_staged_deliveries'::regclass,true)) <> '732a739f3805228f2f26783e41ae5070' then raise exception 'View drift: v_agent_staged_deliveries'; end if;
 if md5(pg_get_viewdef('public.v_deliveries_this_season'::regclass,true)) <> 'dfba58c04a6af096f4cc50673e290e11' then raise exception 'View drift: v_deliveries_this_season'; end if;
 if md5(pg_get_viewdef('public.v_customer_adjustment_report_orders'::regclass,true)) <> 'f0257efc8ab24e06330249cd9555ead6' then raise exception 'View drift: v_customer_adjustment_report_orders'; end if;
 if md5(pg_get_viewdef('public.v_customer_adjustment_report_replants'::regclass,true)) <> '3d36df41fa86b9efed81b8547e57d198' then raise exception 'View drift: v_customer_adjustment_report_replants'; end if;
 if md5(pg_get_viewdef('public.v_customer_adjustment_report_returns'::regclass,true)) <> '7180c1aea24b611ecda252a7f0a2a832' then raise exception 'View drift: v_customer_adjustment_report_returns'; end if;
 if md5(pg_get_viewdef('public.v_customer_adjustment_report_summary'::regclass,true)) <> 'c4064333bc94a74298fca5b31ee6ecaf' then raise exception 'View drift: v_customer_adjustment_report_summary'; end if;
 if md5(pg_get_viewdef('public.v_on_hand_inventory'::regclass,true)) <> '7844333992b6ff1dd30b52b676585409' then raise exception 'View drift: v_on_hand_inventory'; end if;
 if md5(pg_get_viewdef('public.v_inventory_print_sheet'::regclass,true)) <> '62ba8e7c441ed168d71ebd53b488a76a' then raise exception 'View drift: v_inventory_print_sheet'; end if;
 if md5(pg_get_viewdef('public.v_agent_inventory'::regclass,true)) <> '779c79b652ab834011c02ada74248aa0' then raise exception 'View drift: v_agent_inventory'; end if;
 if md5(pg_get_viewdef('public.v_on_hand_inventory_wide'::regclass,true)) <> '69050c4af79190e882dfee6fc3a79d98' then raise exception 'View drift: v_on_hand_inventory_wide'; end if;
 if exists(select 1 from bayer_shipment_items i join bayer_shipments h on h.id=i.shipment_id where i.user_id is distinct from h.user_id) then raise exception 'Receipt owner mismatch'; end if;
 if exists(select 1 from pg_constraint where contype='f' and confrelid in ('bayer_shipment_items'::regclass,'bayer_year_end_verifications'::regclass)) then raise exception 'Unexpected incoming FK: consolidation needs review'; end if;
end $$;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','products',id,(to_jsonb(r)->>'user_id')::uuid,seed_size_default,null::jsonb,id from public.products r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','order_items',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,null::jsonb,id from public.order_items r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','deliveries',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,null::jsonb,id from public.deliveries r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','returns',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,null::jsonb,id from public.returns r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','replants',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,null::jsonb,id from public.replants r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','bayer_shipment_items',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,to_jsonb(r),id from public.bayer_shipment_items r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','bayer_year_end_verifications',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,to_jsonb(r),id from public.bayer_year_end_verifications r;
insert into ssim_size_audit.facts(run_id,source_table,original_id,owner_id,original_value,original_row,survivor_id) select 'seed-size-v1','staged_delivery_items',id,(to_jsonb(r)->>'user_id')::uuid,seed_size,null::jsonb,id from public.staged_delivery_items r;
do $$ begin
 if (select count(*) from public.products) <> (select count(*) from ssim_size_audit.facts where source_table='products') then raise exception 'Archive coverage: products'; end if;
 if (select count(*) from public.order_items) <> (select count(*) from ssim_size_audit.facts where source_table='order_items') then raise exception 'Archive coverage: order_items'; end if;
 if (select count(*) from public.deliveries) <> (select count(*) from ssim_size_audit.facts where source_table='deliveries') then raise exception 'Archive coverage: deliveries'; end if;
 if (select count(*) from public.returns) <> (select count(*) from ssim_size_audit.facts where source_table='returns') then raise exception 'Archive coverage: returns'; end if;
 if (select count(*) from public.replants) <> (select count(*) from ssim_size_audit.facts where source_table='replants') then raise exception 'Archive coverage: replants'; end if;
 if (select count(*) from public.bayer_shipment_items) <> (select count(*) from ssim_size_audit.facts where source_table='bayer_shipment_items') then raise exception 'Archive coverage: bayer_shipment_items'; end if;
 if (select count(*) from public.bayer_year_end_verifications) <> (select count(*) from ssim_size_audit.facts where source_table='bayer_year_end_verifications') then raise exception 'Archive coverage: bayer_year_end_verifications'; end if;
 if (select count(*) from public.staged_delivery_items) <> (select count(*) from ssim_size_audit.facts where source_table='staged_delivery_items') then raise exception 'Archive coverage: staged_delivery_items'; end if;
end $$;
drop trigger trg_order_items_seed_size_corn on public.order_items;
drop trigger trg_deliveries_seed_size_corn on public.deliveries;
drop trigger trg_returns_seed_size_corn on public.returns;
drop trigger trg_replants_seed_size_corn on public.replants;
drop trigger trg_bayer_shipment_items_seed_size_corn on public.bayer_shipment_items;
drop trigger trg_staged_delivery_items_seed_size_corn on public.staged_delivery_items;
drop function public.validate_required_seed_size_for_corn();
drop index public.bayer_shipment_items_unique_line_v3;
alter table public.bayer_year_end_verifications drop constraint bayer_year_end_verifications_unique;
alter table public.bayer_shipment_items drop constraint bayer_shipment_items_units_chk;
create temp table merge_bayer_shipment_items on commit drop as
select id,first_value(id) over w as survivor_id,count(*) over g as contributors,
sum(units_received::bigint) over g as signed_units,
bool_and(is_verified) over g as all_verified,
(min(verified_at) over g is not distinct from max(verified_at) over g and count(verified_at) over g=count(*) over g
and min(verified_by::text) over g is not distinct from max(verified_by::text) over g and count(verified_by) over g=count(*) over g) as same_event
from public.bayer_shipment_items window g as(partition by shipment_id,product_id,treatment_id,lower(coalesce(package_type,'bag'))),w as(partition by shipment_id,product_id,treatment_id,lower(coalesce(package_type,'bag')) order by created_at,id rows between unbounded preceding and unbounded following);
update ssim_size_audit.facts a set survivor_id=m.survivor_id from merge_bayer_shipment_items m where a.source_table='bayer_shipment_items' and a.original_id=m.id;
alter table public.bayer_shipment_items disable trigger trg_bayer_shipment_items_verified_meta;
update public.bayer_shipment_items r set
 units_received=m.signed_units::integer,
package_type=lower(coalesce(r.package_type,'bag')),
is_verified=(m.all_verified and (m.contributors=1 or m.same_event)),
verified_at=case when m.all_verified and (m.contributors=1 or m.same_event) then r.verified_at else null end,
verified_by=case when m.all_verified and (m.contributors=1 or m.same_event) then r.verified_by else null end
from merge_bayer_shipment_items m where m.id=m.survivor_id and r.id=m.id and (m.contributors>1 or r.package_type is distinct from lower(coalesce(r.package_type,'bag')));
delete from public.bayer_shipment_items r using merge_bayer_shipment_items m where r.id=m.id and m.id<>m.survivor_id;
alter table public.bayer_shipment_items enable trigger trg_bayer_shipment_items_verified_meta;
create temp table merge_bayer_year_end_verifications on commit drop as
select id,first_value(id) over w as survivor_id,count(*) over g as contributors,

bool_and(is_verified) over g as all_verified,
(min(verified_at) over g is not distinct from max(verified_at) over g and count(verified_at) over g=count(*) over g
and min(verified_by::text) over g is not distinct from max(verified_by::text) over g and count(verified_by) over g=count(*) over g) as same_event
from public.bayer_year_end_verifications window g as(partition by user_id,season_year,product_id,treatment_id,lower(coalesce(package_type,'bag'))),w as(partition by user_id,season_year,product_id,treatment_id,lower(coalesce(package_type,'bag')) order by created_at,id rows between unbounded preceding and unbounded following);
update ssim_size_audit.facts a set survivor_id=m.survivor_id from merge_bayer_year_end_verifications m where a.source_table='bayer_year_end_verifications' and a.original_id=m.id;
alter table public.bayer_year_end_verifications disable trigger trg_bayer_year_end_verifications_verified_meta;
update public.bayer_year_end_verifications r set

package_type=lower(coalesce(r.package_type,'bag')),
is_verified=(m.all_verified and (m.contributors=1 or m.same_event)),
verified_at=case when m.all_verified and (m.contributors=1 or m.same_event) then r.verified_at else null end,
verified_by=case when m.all_verified and (m.contributors=1 or m.same_event) then r.verified_by else null end
from merge_bayer_year_end_verifications m where m.id=m.survivor_id and r.id=m.id and (m.contributors>1 or r.package_type is distinct from lower(coalesce(r.package_type,'bag')));
delete from public.bayer_year_end_verifications r using merge_bayer_year_end_verifications m where r.id=m.id and m.id<>m.survivor_id;
alter table public.bayer_year_end_verifications enable trigger trg_bayer_year_end_verifications_verified_meta;
create unique index bayer_shipment_items_unique_line_v4 on public.bayer_shipment_items(shipment_id,product_id,treatment_id,package_type);
alter table public.bayer_year_end_verifications alter column package_type set not null;
alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_unique unique(user_id,season_year,product_id,treatment_id,package_type);
drop view public.v_on_hand_inventory_wide;
drop view public.v_agent_inventory;
drop view public.v_inventory_print_sheet;
drop view public.v_agent_staged_deliveries;
drop view public.v_agent_order_fulfillment;
drop view public.v_agent_customer_orders;
drop view public.v_agent_bayer_shipments;
drop view public.v_on_hand_inventory;
drop view public.v_customer_adjustment_report_summary;
drop view public.v_customer_adjustment_report_returns;
drop view public.v_customer_adjustment_report_replants;
drop view public.v_customer_adjustment_report_orders;
drop view public.v_deliveries_this_season;
drop view public.v_customer_adjustment_report_deliveries;
drop view public.v_order_items_this_season;
drop view public.v_agent_customer_current_season_orders;
drop view public.v_staged_inventory_by_item;
drop view public.v_staged_deliveries;
drop view public.v_agent_customer_replants;
drop view public.v_agent_customer_returns;
drop view public.v_agent_customer_deliveries;
drop view public.v_replants_this_season;
drop view public.v_returns_this_season;
drop view public.v_bayer_year_end_totals;
drop view public.v_bayer_shipments;
drop view public.v_delivery_customer_order_status;
drop index public.deliveries_user_season_product_treatment_seed_size_idx;
CREATE INDEX deliveries_user_season_product_treatment_package_idx ON public.deliveries USING btree (user_id, season_year, product_id, treatment_id, package_type);
drop index public.replants_user_season_product_treatment_seed_size_idx;
CREATE INDEX replants_user_season_product_treatment_package_idx ON public.replants USING btree (user_id, season_year, product_id, treatment_id, package_type);
drop index public.bayer_shipment_items_user_product_treatment_seed_size_idx;
CREATE INDEX bayer_shipment_items_user_product_treatment_package_idx ON public.bayer_shipment_items USING btree (user_id, product_id, treatment_id, package_type);
drop index public.returns_user_season_product_treatment_seed_size_idx;
CREATE INDEX returns_user_season_product_treatment_package_idx ON public.returns USING btree (user_id, season_year, product_id, treatment_id, package_type);
alter table public.products drop column seed_size_default;
alter table public.order_items drop column seed_size;
alter table public.deliveries drop column seed_size;
alter table public.returns drop column seed_size;
alter table public.replants drop column seed_size;
alter table public.bayer_shipment_items drop column seed_size;
alter table public.bayer_year_end_verifications drop column seed_size;
alter table public.staged_delivery_items drop column seed_size;
create view public.v_delivery_customer_order_status with (security_invoker=true) as
 WITH delivered AS (
         SELECT d_1.user_id,
            d_1.order_item_id,
            sum(d_1.units_delivered)::integer AS delivered_units
           FROM deliveries d_1
          WHERE d_1.user_id = auth.uid() AND d_1.order_item_id IS NOT NULL
          GROUP BY d_1.user_id, d_1.order_item_id
        ), returned AS (
         SELECT r_1.user_id,
            r_1.order_item_id,
            sum(r_1.units_returned)::integer AS returned_units
           FROM returns r_1
          WHERE r_1.user_id = auth.uid() AND r_1.order_item_id IS NOT NULL
          GROUP BY r_1.user_id, r_1.order_item_id
        ), replanted AS (
         SELECT rp_1.user_id,
            rp_1.order_item_id,
            sum(rp_1.units_replanted)::integer AS replanted_units
           FROM replants rp_1
          WHERE rp_1.user_id = auth.uid() AND rp_1.order_item_id IS NOT NULL
          GROUP BY rp_1.user_id, rp_1.order_item_id
        )
 SELECT o.season_year,
    o.customer_id,
    c.customer_name,
    c.farm_name,
    o.id AS order_id,
    o.order_date,
    oi.id AS order_item_id,
    oi.product_id,
    p.product_name,
    p.crop,
    oi.treatment_id,
    t.treatment_name,
    oi.package_type,
    oi.units AS ordered_units,
    COALESCE(d.delivered_units, 0) AS delivered_units,
    COALESCE(r.returned_units, 0) AS returned_units,
    COALESCE(rp.replanted_units, 0) AS replanted_units,
    oi.units - COALESCE(d.delivered_units, 0) - COALESCE(rp.replanted_units, 0) + COALESCE(r.returned_units, 0) AS net_units,
        CASE
            WHEN (oi.units - COALESCE(d.delivered_units, 0) - COALESCE(rp.replanted_units, 0) + COALESCE(r.returned_units, 0)) <= 0 THEN true
            ELSE false
        END AS is_complete
   FROM orders o
     JOIN customers c ON c.id = o.customer_id AND c.user_id = o.user_id
     JOIN order_items oi ON oi.order_id = o.id AND oi.user_id = o.user_id
     JOIN products p ON p.id = oi.product_id
     JOIN treatments t ON t.id = oi.treatment_id
     LEFT JOIN delivered d ON d.order_item_id = oi.id AND d.user_id = o.user_id
     LEFT JOIN returned r ON r.order_item_id = oi.id AND r.user_id = o.user_id
     LEFT JOIN replanted rp ON rp.order_item_id = oi.id AND rp.user_id = o.user_id
  WHERE o.user_id = auth.uid();
alter view public.v_delivery_customer_order_status owner to postgres;
grant all on public.v_delivery_customer_order_status to service_role;
grant INSERT on public.v_delivery_customer_order_status to anon;
grant SELECT on public.v_delivery_customer_order_status to anon;
grant UPDATE on public.v_delivery_customer_order_status to anon;
grant DELETE on public.v_delivery_customer_order_status to anon;
grant TRUNCATE on public.v_delivery_customer_order_status to anon;
grant REFERENCES on public.v_delivery_customer_order_status to anon;
grant TRIGGER on public.v_delivery_customer_order_status to anon;
grant INSERT on public.v_delivery_customer_order_status to authenticated;
grant SELECT on public.v_delivery_customer_order_status to authenticated;
grant UPDATE on public.v_delivery_customer_order_status to authenticated;
grant DELETE on public.v_delivery_customer_order_status to authenticated;
grant TRUNCATE on public.v_delivery_customer_order_status to authenticated;
grant REFERENCES on public.v_delivery_customer_order_status to authenticated;
grant TRIGGER on public.v_delivery_customer_order_status to authenticated;
create view public.v_bayer_shipments with (security_invoker=true) as
 SELECT s.id AS shipment_id,
    s.shipment_date,
    s.season_year,
    s.shipment_number,
    i.id AS shipment_item_id,
    i.product_id,
    p.product_name,
    p.crop,
    i.treatment_id,
    t.treatment_name,
    i.package_type,
    i.units_received,
    i.is_verified,
    i.verified_at,
    i.verified_by,
    s.created_at,
    s.updated_at
   FROM bayer_shipments s
     JOIN bayer_shipment_items i ON i.shipment_id = s.id
     JOIN products p ON p.id = i.product_id
     JOIN treatments t ON t.id = i.treatment_id
  WHERE s.user_id = auth.uid() AND i.user_id = auth.uid();
alter view public.v_bayer_shipments owner to postgres;
grant all on public.v_bayer_shipments to service_role;
grant INSERT on public.v_bayer_shipments to anon;
grant SELECT on public.v_bayer_shipments to anon;
grant UPDATE on public.v_bayer_shipments to anon;
grant DELETE on public.v_bayer_shipments to anon;
grant TRUNCATE on public.v_bayer_shipments to anon;
grant REFERENCES on public.v_bayer_shipments to anon;
grant TRIGGER on public.v_bayer_shipments to anon;
grant INSERT on public.v_bayer_shipments to authenticated;
grant SELECT on public.v_bayer_shipments to authenticated;
grant UPDATE on public.v_bayer_shipments to authenticated;
grant DELETE on public.v_bayer_shipments to authenticated;
grant TRUNCATE on public.v_bayer_shipments to authenticated;
grant REFERENCES on public.v_bayer_shipments to authenticated;
grant TRIGGER on public.v_bayer_shipments to authenticated;
create view public.v_bayer_year_end_totals with (security_invoker=true) as
 SELECT s.season_year,
    i.product_id,
    p.product_name,
    i.treatment_id,
    t.treatment_name,
    i.package_type,
    sum(i.units_received)::integer AS net_units,
    COALESCE(v.is_verified, false) AS is_verified,
    v.verified_at,
    v.verified_by
   FROM bayer_shipments s
     JOIN bayer_shipment_items i ON i.shipment_id = s.id
     JOIN products p ON p.id = i.product_id
     JOIN treatments t ON t.id = i.treatment_id
     LEFT JOIN bayer_year_end_verifications v ON v.user_id = s.user_id AND v.season_year = s.season_year AND v.product_id = i.product_id AND v.treatment_id = i.treatment_id AND NOT v.package_type IS DISTINCT FROM i.package_type
  WHERE s.user_id = auth.uid()
  GROUP BY s.season_year, i.product_id, p.product_name, i.treatment_id, t.treatment_name, i.package_type, v.is_verified, v.verified_at, v.verified_by;
alter view public.v_bayer_year_end_totals owner to postgres;
grant all on public.v_bayer_year_end_totals to service_role;
grant INSERT on public.v_bayer_year_end_totals to anon;
grant SELECT on public.v_bayer_year_end_totals to anon;
grant UPDATE on public.v_bayer_year_end_totals to anon;
grant DELETE on public.v_bayer_year_end_totals to anon;
grant TRUNCATE on public.v_bayer_year_end_totals to anon;
grant REFERENCES on public.v_bayer_year_end_totals to anon;
grant TRIGGER on public.v_bayer_year_end_totals to anon;
grant INSERT on public.v_bayer_year_end_totals to authenticated;
grant SELECT on public.v_bayer_year_end_totals to authenticated;
grant UPDATE on public.v_bayer_year_end_totals to authenticated;
grant DELETE on public.v_bayer_year_end_totals to authenticated;
grant TRUNCATE on public.v_bayer_year_end_totals to authenticated;
grant REFERENCES on public.v_bayer_year_end_totals to authenticated;
grant TRIGGER on public.v_bayer_year_end_totals to authenticated;
create view public.v_returns_this_season with (security_invoker=true) as
 SELECT r.id AS return_id,
    r.return_date,
    r.season_year,
    r.customer_id,
    c.customer_name,
    r.product_id,
    p.product_name,
    p.crop,
    r.treatment_id,
    t.treatment_name,
    r.package_type,
    r.units_returned,
    r.order_id,
    r.order_item_id,
    r.notes,
    r.created_at,
    r.updated_at
   FROM returns r
     JOIN customers c ON c.id = r.customer_id
     JOIN products p ON p.id = r.product_id
     JOIN treatments t ON t.id = r.treatment_id
  WHERE r.user_id = auth.uid() AND c.user_id = auth.uid() AND r.season_year = (( SELECT max(pr.season_year) AS max
           FROM pricing pr));
alter view public.v_returns_this_season owner to postgres;
grant all on public.v_returns_this_season to service_role;
grant INSERT on public.v_returns_this_season to anon;
grant SELECT on public.v_returns_this_season to anon;
grant UPDATE on public.v_returns_this_season to anon;
grant DELETE on public.v_returns_this_season to anon;
grant TRUNCATE on public.v_returns_this_season to anon;
grant REFERENCES on public.v_returns_this_season to anon;
grant TRIGGER on public.v_returns_this_season to anon;
grant INSERT on public.v_returns_this_season to authenticated;
grant SELECT on public.v_returns_this_season to authenticated;
grant UPDATE on public.v_returns_this_season to authenticated;
grant DELETE on public.v_returns_this_season to authenticated;
grant TRUNCATE on public.v_returns_this_season to authenticated;
grant REFERENCES on public.v_returns_this_season to authenticated;
grant TRIGGER on public.v_returns_this_season to authenticated;
create view public.v_replants_this_season with (security_invoker=true) as
 SELECT rp.id AS replant_id,
    rp.replant_date,
    rp.season_year,
    rp.customer_id,
    c.customer_name,
    rp.product_id,
    p.product_name,
    p.crop,
    rp.treatment_id,
    t.treatment_name,
    rp.package_type,
    rp.units_replanted,
    rp.order_id,
    rp.order_item_id,
    rp.original_delivery_id,
    rp.original_return_id,
    rp.replant_reason,
    rp.notes,
    rp.created_at,
    rp.updated_at
   FROM replants rp
     JOIN customers c ON c.id = rp.customer_id
     JOIN products p ON p.id = rp.product_id
     JOIN treatments t ON t.id = rp.treatment_id
  WHERE rp.user_id = auth.uid() AND c.user_id = auth.uid() AND rp.season_year = (( SELECT max(pr.season_year) AS max
           FROM pricing pr));
alter view public.v_replants_this_season owner to postgres;
grant all on public.v_replants_this_season to service_role;
grant INSERT on public.v_replants_this_season to anon;
grant SELECT on public.v_replants_this_season to anon;
grant UPDATE on public.v_replants_this_season to anon;
grant DELETE on public.v_replants_this_season to anon;
grant TRUNCATE on public.v_replants_this_season to anon;
grant REFERENCES on public.v_replants_this_season to anon;
grant TRIGGER on public.v_replants_this_season to anon;
grant INSERT on public.v_replants_this_season to authenticated;
grant SELECT on public.v_replants_this_season to authenticated;
grant UPDATE on public.v_replants_this_season to authenticated;
grant DELETE on public.v_replants_this_season to authenticated;
grant TRUNCATE on public.v_replants_this_season to authenticated;
grant REFERENCES on public.v_replants_this_season to authenticated;
grant TRIGGER on public.v_replants_this_season to authenticated;
create view public.v_agent_customer_deliveries with (security_invoker=true) as
 SELECT d.id AS delivery_id,
    d.delivery_date,
    d.season_year,
    d.customer_id,
    c.customer_name,
    c.farm_name,
    d.product_id,
    p.product_name,
    d.treatment_id,
    t.treatment_name,
    d.package_type,
    d.units_delivered,
    d.order_id,
    d.order_item_id,
    d.notes,
    d.created_at
   FROM deliveries d
     JOIN customers c ON c.id = d.customer_id AND c.user_id = d.user_id
     JOIN products p ON p.id = d.product_id
     JOIN treatments t ON t.id = d.treatment_id
  WHERE d.user_id = auth.uid();
alter view public.v_agent_customer_deliveries owner to postgres;
grant all on public.v_agent_customer_deliveries to service_role;
grant INSERT on public.v_agent_customer_deliveries to anon;
grant SELECT on public.v_agent_customer_deliveries to anon;
grant UPDATE on public.v_agent_customer_deliveries to anon;
grant DELETE on public.v_agent_customer_deliveries to anon;
grant TRUNCATE on public.v_agent_customer_deliveries to anon;
grant REFERENCES on public.v_agent_customer_deliveries to anon;
grant TRIGGER on public.v_agent_customer_deliveries to anon;
grant INSERT on public.v_agent_customer_deliveries to authenticated;
grant SELECT on public.v_agent_customer_deliveries to authenticated;
grant UPDATE on public.v_agent_customer_deliveries to authenticated;
grant DELETE on public.v_agent_customer_deliveries to authenticated;
grant TRUNCATE on public.v_agent_customer_deliveries to authenticated;
grant REFERENCES on public.v_agent_customer_deliveries to authenticated;
grant TRIGGER on public.v_agent_customer_deliveries to authenticated;
create view public.v_agent_customer_returns with (security_invoker=true) as
 SELECT r.id AS return_id,
    r.return_date,
    r.season_year,
    r.customer_id,
    c.customer_name,
    c.farm_name,
    r.product_id,
    p.product_name,
    r.treatment_id,
    t.treatment_name,
    r.package_type,
    r.units_returned,
    r.order_id,
    r.order_item_id,
    r.notes,
    r.created_at
   FROM returns r
     JOIN customers c ON c.id = r.customer_id AND c.user_id = r.user_id
     JOIN products p ON p.id = r.product_id
     JOIN treatments t ON t.id = r.treatment_id
  WHERE r.user_id = auth.uid();
alter view public.v_agent_customer_returns owner to postgres;
grant all on public.v_agent_customer_returns to service_role;
grant INSERT on public.v_agent_customer_returns to anon;
grant SELECT on public.v_agent_customer_returns to anon;
grant UPDATE on public.v_agent_customer_returns to anon;
grant DELETE on public.v_agent_customer_returns to anon;
grant TRUNCATE on public.v_agent_customer_returns to anon;
grant REFERENCES on public.v_agent_customer_returns to anon;
grant TRIGGER on public.v_agent_customer_returns to anon;
grant INSERT on public.v_agent_customer_returns to authenticated;
grant SELECT on public.v_agent_customer_returns to authenticated;
grant UPDATE on public.v_agent_customer_returns to authenticated;
grant DELETE on public.v_agent_customer_returns to authenticated;
grant TRUNCATE on public.v_agent_customer_returns to authenticated;
grant REFERENCES on public.v_agent_customer_returns to authenticated;
grant TRIGGER on public.v_agent_customer_returns to authenticated;
create view public.v_agent_customer_replants with (security_invoker=true) as
 SELECT rp.id AS replant_id,
    rp.replant_date,
    rp.season_year,
    rp.customer_id,
    c.customer_name,
    c.farm_name,
    rp.product_id,
    p.product_name,
    rp.treatment_id,
    t.treatment_name,
    rp.package_type,
    rp.units_replanted,
    rp.order_id,
    rp.order_item_id,
    rp.notes,
    rp.created_at
   FROM replants rp
     JOIN customers c ON c.id = rp.customer_id AND c.user_id = rp.user_id
     JOIN products p ON p.id = rp.product_id
     JOIN treatments t ON t.id = rp.treatment_id
  WHERE rp.user_id = auth.uid();
alter view public.v_agent_customer_replants owner to postgres;
grant all on public.v_agent_customer_replants to service_role;
grant INSERT on public.v_agent_customer_replants to anon;
grant SELECT on public.v_agent_customer_replants to anon;
grant UPDATE on public.v_agent_customer_replants to anon;
grant DELETE on public.v_agent_customer_replants to anon;
grant TRUNCATE on public.v_agent_customer_replants to anon;
grant REFERENCES on public.v_agent_customer_replants to anon;
grant TRIGGER on public.v_agent_customer_replants to anon;
grant INSERT on public.v_agent_customer_replants to authenticated;
grant SELECT on public.v_agent_customer_replants to authenticated;
grant UPDATE on public.v_agent_customer_replants to authenticated;
grant DELETE on public.v_agent_customer_replants to authenticated;
grant TRUNCATE on public.v_agent_customer_replants to authenticated;
grant REFERENCES on public.v_agent_customer_replants to authenticated;
grant TRIGGER on public.v_agent_customer_replants to authenticated;
create view public.v_staged_deliveries with (security_invoker=true) as
 SELECT sd.id AS staged_delivery_id,
    sdi.id AS staged_delivery_item_id,
    sd.user_id,
    sd.customer_id,
    c.customer_name,
    c.farm_name,
    sd.season_year,
    sd.staged_date,
    sd.notes,
    sd.status,
    sd.converted_at,
    sd.created_at,
    sd.updated_at,
    sdi.product_id,
    p.product_name,
    sdi.treatment_id,
    t.treatment_name,
    sdi.package_type,
    sdi.units_staged
   FROM staged_deliveries sd
     JOIN customers c ON c.id = sd.customer_id AND c.user_id = sd.user_id
     JOIN staged_delivery_items sdi ON sdi.staged_delivery_id = sd.id AND sdi.user_id = sd.user_id
     JOIN products p ON p.id = sdi.product_id
     JOIN treatments t ON t.id = sdi.treatment_id
  WHERE sd.user_id = auth.uid();
alter view public.v_staged_deliveries owner to postgres;
grant all on public.v_staged_deliveries to service_role;
grant INSERT on public.v_staged_deliveries to anon;
grant SELECT on public.v_staged_deliveries to anon;
grant UPDATE on public.v_staged_deliveries to anon;
grant DELETE on public.v_staged_deliveries to anon;
grant TRUNCATE on public.v_staged_deliveries to anon;
grant REFERENCES on public.v_staged_deliveries to anon;
grant TRIGGER on public.v_staged_deliveries to anon;
grant INSERT on public.v_staged_deliveries to authenticated;
grant SELECT on public.v_staged_deliveries to authenticated;
grant UPDATE on public.v_staged_deliveries to authenticated;
grant DELETE on public.v_staged_deliveries to authenticated;
grant TRUNCATE on public.v_staged_deliveries to authenticated;
grant REFERENCES on public.v_staged_deliveries to authenticated;
grant TRIGGER on public.v_staged_deliveries to authenticated;
create view public.v_staged_inventory_by_item with (security_invoker=true) as
 SELECT sd.user_id,
    sd.season_year,
    sdi.product_id,
    p.product_name,
    sdi.treatment_id,
    t.treatment_name,
    sdi.package_type,
    sum(sdi.units_staged)::integer AS units_staged
   FROM staged_delivery_items sdi
     JOIN staged_deliveries sd ON sd.id = sdi.staged_delivery_id
     JOIN products p ON p.id = sdi.product_id
     JOIN treatments t ON t.id = sdi.treatment_id
  WHERE sd.user_id = auth.uid() AND sd.status = 'in_progress'::text
  GROUP BY sd.user_id, sd.season_year, sdi.product_id, p.product_name, sdi.treatment_id, t.treatment_name, sdi.package_type;
alter view public.v_staged_inventory_by_item owner to postgres;
grant all on public.v_staged_inventory_by_item to service_role;
grant INSERT on public.v_staged_inventory_by_item to anon;
grant SELECT on public.v_staged_inventory_by_item to anon;
grant UPDATE on public.v_staged_inventory_by_item to anon;
grant DELETE on public.v_staged_inventory_by_item to anon;
grant TRUNCATE on public.v_staged_inventory_by_item to anon;
grant REFERENCES on public.v_staged_inventory_by_item to anon;
grant TRIGGER on public.v_staged_inventory_by_item to anon;
grant INSERT on public.v_staged_inventory_by_item to authenticated;
grant SELECT on public.v_staged_inventory_by_item to authenticated;
grant UPDATE on public.v_staged_inventory_by_item to authenticated;
grant DELETE on public.v_staged_inventory_by_item to authenticated;
grant TRUNCATE on public.v_staged_inventory_by_item to authenticated;
grant REFERENCES on public.v_staged_inventory_by_item to authenticated;
grant TRIGGER on public.v_staged_inventory_by_item to authenticated;
create view public.v_agent_customer_current_season_orders with (security_invoker=true) as
 SELECT o.user_id,
    oi.id AS order_item_id,
    oi.order_id,
    o.season_year,
    o.order_date,
    o.customer_id,
    c.customer_name,
    c.farm_name,
    oi.product_id,
    p.product_name,
    p.crop,
    oi.treatment_id,
    t.treatment_name,
    oi.package_type,
    oi.units AS units_ordered,
    o.early_pay_pct > 0::numeric AS early_pay,
    o.early_pay_pct,
    o.brand_grower_pct,
    oi.retail_price_per_unit,
    oi.brand_grower_discount_amount,
    oi.tote_bulk_discount_amount,
    oi.early_pay_discount_amount,
    oi.line_total_after_all_discounts,
    oi.break_even_price_per_unit,
    oi.profit_per_unit,
    oi.total_profit AS line_total_profit,
    o.created_at AS order_created_at
   FROM order_items oi
     JOIN orders o ON o.id = oi.order_id
     JOIN customers c ON c.id = o.customer_id
     JOIN products p ON p.id = oi.product_id
     JOIN treatments t ON t.id = oi.treatment_id
  WHERE o.user_id = auth.uid() AND oi.user_id = auth.uid();
alter view public.v_agent_customer_current_season_orders owner to postgres;
grant all on public.v_agent_customer_current_season_orders to service_role;
grant INSERT on public.v_agent_customer_current_season_orders to anon;
grant SELECT on public.v_agent_customer_current_season_orders to anon;
grant UPDATE on public.v_agent_customer_current_season_orders to anon;
grant DELETE on public.v_agent_customer_current_season_orders to anon;
grant TRUNCATE on public.v_agent_customer_current_season_orders to anon;
grant REFERENCES on public.v_agent_customer_current_season_orders to anon;
grant TRIGGER on public.v_agent_customer_current_season_orders to anon;
grant INSERT on public.v_agent_customer_current_season_orders to authenticated;
grant SELECT on public.v_agent_customer_current_season_orders to authenticated;
grant UPDATE on public.v_agent_customer_current_season_orders to authenticated;
grant DELETE on public.v_agent_customer_current_season_orders to authenticated;
grant TRUNCATE on public.v_agent_customer_current_season_orders to authenticated;
grant REFERENCES on public.v_agent_customer_current_season_orders to authenticated;
grant TRIGGER on public.v_agent_customer_current_season_orders to authenticated;
create view public.v_order_items_this_season with (security_invoker=true) as
 SELECT oi.id AS order_item_id,
    oi.order_id,
    o.order_date,
    o.customer_id,
    c.customer_name,
    o.notes,
    oi.product_id,
    p.product_name,
    oi.treatment_id,
    t.treatment_name,
    oi.package_type,
    oi.units,
    oi.retail_price_per_unit,
    o.brand_grower_pct,
    o.early_pay_pct,
    oi.brand_grower_discount_amount,
    oi.tote_bulk_discount_amount,
    oi.early_pay_discount_amount,
    oi.line_total_after_discounts_before_early_pay,
    oi.line_total_after_all_discounts,
    oi.break_even_price_per_unit,
    oi.profit_per_unit,
    oi.total_profit AS line_total_profit
   FROM order_items oi
     JOIN orders o ON o.id = oi.order_id
     JOIN customers c ON c.id = o.customer_id
     JOIN products p ON p.id = oi.product_id
     JOIN treatments t ON t.id = oi.treatment_id
  WHERE oi.user_id = auth.uid() AND o.user_id = auth.uid() AND c.user_id = auth.uid() AND o.season_year = (( SELECT max(pr.season_year) AS max
           FROM pricing pr));
alter view public.v_order_items_this_season owner to postgres;
grant all on public.v_order_items_this_season to service_role;
grant INSERT on public.v_order_items_this_season to anon;
grant SELECT on public.v_order_items_this_season to anon;
grant UPDATE on public.v_order_items_this_season to anon;
grant DELETE on public.v_order_items_this_season to anon;
grant TRUNCATE on public.v_order_items_this_season to anon;
grant REFERENCES on public.v_order_items_this_season to anon;
grant TRIGGER on public.v_order_items_this_season to anon;
grant INSERT on public.v_order_items_this_season to authenticated;
grant SELECT on public.v_order_items_this_season to authenticated;
grant UPDATE on public.v_order_items_this_season to authenticated;
grant DELETE on public.v_order_items_this_season to authenticated;
grant TRUNCATE on public.v_order_items_this_season to authenticated;
grant REFERENCES on public.v_order_items_this_season to authenticated;
grant TRIGGER on public.v_order_items_this_season to authenticated;
create view public.v_customer_adjustment_report_deliveries with (security_invoker=true) as
 SELECT d.user_id,
    d.season_year,
    d.customer_id,
    c.customer_name,
    c.farm_name,
    d.delivery_header_id,
    d.id AS delivery_id,
    d.delivery_date,
    d.product_id,
    p.product_name,
    d.treatment_id,
    t.treatment_name,
    d.package_type,
    d.units_delivered,
    d.notes
   FROM deliveries d
     JOIN customers c ON c.id = d.customer_id
     JOIN products p ON p.id = d.product_id
     JOIN treatments t ON t.id = d.treatment_id
  WHERE d.user_id = auth.uid();
alter view public.v_customer_adjustment_report_deliveries owner to postgres;
grant all on public.v_customer_adjustment_report_deliveries to service_role;
grant INSERT on public.v_customer_adjustment_report_deliveries to anon;
grant SELECT on public.v_customer_adjustment_report_deliveries to anon;
grant UPDATE on public.v_customer_adjustment_report_deliveries to anon;
grant DELETE on public.v_customer_adjustment_report_deliveries to anon;
grant TRUNCATE on public.v_customer_adjustment_report_deliveries to anon;
grant REFERENCES on public.v_customer_adjustment_report_deliveries to anon;
grant TRIGGER on public.v_customer_adjustment_report_deliveries to anon;
grant INSERT on public.v_customer_adjustment_report_deliveries to authenticated;
grant SELECT on public.v_customer_adjustment_report_deliveries to authenticated;
grant UPDATE on public.v_customer_adjustment_report_deliveries to authenticated;
grant DELETE on public.v_customer_adjustment_report_deliveries to authenticated;
grant TRUNCATE on public.v_customer_adjustment_report_deliveries to authenticated;
grant REFERENCES on public.v_customer_adjustment_report_deliveries to authenticated;
grant TRIGGER on public.v_customer_adjustment_report_deliveries to authenticated;
create view public.v_deliveries_this_season with (security_invoker=true) as
 SELECT d.id AS delivery_id,
    d.delivery_date,
    d.season_year,
    d.customer_id,
    c.customer_name,
    d.product_id,
    p.product_name,
    d.treatment_id,
    t.treatment_name,
    d.units_delivered,
    d.package_type,
    d.order_id,
    d.order_item_id,
    d.notes,
    d.delivery_header_id,
    d.created_at,
    d.updated_at
   FROM deliveries d
     JOIN customers c ON c.id = d.customer_id
     JOIN products p ON p.id = d.product_id
     JOIN treatments t ON t.id = d.treatment_id
  WHERE d.season_year = (( SELECT max(v_pricing_seasons.season_year) AS max
           FROM v_pricing_seasons)) AND d.user_id = auth.uid();
alter view public.v_deliveries_this_season owner to postgres;
grant all on public.v_deliveries_this_season to service_role;
grant INSERT on public.v_deliveries_this_season to anon;
grant SELECT on public.v_deliveries_this_season to anon;
grant UPDATE on public.v_deliveries_this_season to anon;
grant DELETE on public.v_deliveries_this_season to anon;
grant TRUNCATE on public.v_deliveries_this_season to anon;
grant REFERENCES on public.v_deliveries_this_season to anon;
grant TRIGGER on public.v_deliveries_this_season to anon;
grant INSERT on public.v_deliveries_this_season to authenticated;
grant SELECT on public.v_deliveries_this_season to authenticated;
grant UPDATE on public.v_deliveries_this_season to authenticated;
grant DELETE on public.v_deliveries_this_season to authenticated;
grant TRUNCATE on public.v_deliveries_this_season to authenticated;
grant REFERENCES on public.v_deliveries_this_season to authenticated;
grant TRIGGER on public.v_deliveries_this_season to authenticated;
create view public.v_customer_adjustment_report_orders with (security_invoker=true) as
 SELECT o.user_id,
    o.season_year,
    o.customer_id,
    c.customer_name,
    c.farm_name,
    o.id AS order_id,
    oi.id AS order_item_id,
    o.order_date,
    oi.product_id,
    p.product_name,
    oi.treatment_id,
    t.treatment_name,
    oi.package_type,
    oi.retail_price_per_unit,
    oi.retail_price_per_unit - COALESCE(oi.brand_grower_discount_amount, 0::numeric) - COALESCE(oi.tote_bulk_discount_amount, 0::numeric) AS sale_price_per_unit,
    oi.units AS units_ordered,
    COALESCE(o.early_pay_pct, 0::numeric)::integer AS early_pay_discount_pct,
    COALESCE(o.brand_grower_pct, 0::numeric)::integer AS brand_grower_discount_pct,
    (COALESCE(o.brand_grower_pct, 0::numeric) + COALESCE(o.early_pay_pct, 0::numeric))::integer AS total_discount_pct,
    oi.line_total_after_all_discounts AS line_total,
    o.notes
   FROM orders o
     JOIN order_items oi ON oi.order_id = o.id
     JOIN customers c ON c.id = o.customer_id
     JOIN products p ON p.id = oi.product_id
     JOIN treatments t ON t.id = oi.treatment_id
  WHERE o.user_id = auth.uid();
alter view public.v_customer_adjustment_report_orders owner to postgres;
grant all on public.v_customer_adjustment_report_orders to service_role;
grant INSERT on public.v_customer_adjustment_report_orders to anon;
grant SELECT on public.v_customer_adjustment_report_orders to anon;
grant UPDATE on public.v_customer_adjustment_report_orders to anon;
grant DELETE on public.v_customer_adjustment_report_orders to anon;
grant TRUNCATE on public.v_customer_adjustment_report_orders to anon;
grant REFERENCES on public.v_customer_adjustment_report_orders to anon;
grant TRIGGER on public.v_customer_adjustment_report_orders to anon;
grant INSERT on public.v_customer_adjustment_report_orders to authenticated;
grant SELECT on public.v_customer_adjustment_report_orders to authenticated;
grant UPDATE on public.v_customer_adjustment_report_orders to authenticated;
grant DELETE on public.v_customer_adjustment_report_orders to authenticated;
grant TRUNCATE on public.v_customer_adjustment_report_orders to authenticated;
grant REFERENCES on public.v_customer_adjustment_report_orders to authenticated;
grant TRIGGER on public.v_customer_adjustment_report_orders to authenticated;
create view public.v_customer_adjustment_report_replants with (security_invoker=true) as
 SELECT rp.user_id,
    rp.season_year,
    rp.customer_id,
    c.customer_name,
    c.farm_name,
    rp.id AS replant_id,
    rp.replant_date,
    rp.product_id,
    p.product_name,
    rp.treatment_id,
    t.treatment_name,
    rp.package_type,
    rp.units_replanted,
    rp.notes
   FROM replants rp
     JOIN customers c ON c.id = rp.customer_id
     JOIN products p ON p.id = rp.product_id
     JOIN treatments t ON t.id = rp.treatment_id
  WHERE rp.user_id = auth.uid();
alter view public.v_customer_adjustment_report_replants owner to postgres;
grant all on public.v_customer_adjustment_report_replants to service_role;
grant INSERT on public.v_customer_adjustment_report_replants to anon;
grant SELECT on public.v_customer_adjustment_report_replants to anon;
grant UPDATE on public.v_customer_adjustment_report_replants to anon;
grant DELETE on public.v_customer_adjustment_report_replants to anon;
grant TRUNCATE on public.v_customer_adjustment_report_replants to anon;
grant REFERENCES on public.v_customer_adjustment_report_replants to anon;
grant TRIGGER on public.v_customer_adjustment_report_replants to anon;
grant INSERT on public.v_customer_adjustment_report_replants to authenticated;
grant SELECT on public.v_customer_adjustment_report_replants to authenticated;
grant UPDATE on public.v_customer_adjustment_report_replants to authenticated;
grant DELETE on public.v_customer_adjustment_report_replants to authenticated;
grant TRUNCATE on public.v_customer_adjustment_report_replants to authenticated;
grant REFERENCES on public.v_customer_adjustment_report_replants to authenticated;
grant TRIGGER on public.v_customer_adjustment_report_replants to authenticated;
create view public.v_customer_adjustment_report_returns with (security_invoker=true) as
 SELECT r.user_id,
    r.season_year,
    r.customer_id,
    c.customer_name,
    c.farm_name,
    r.id AS return_id,
    r.return_date,
    r.product_id,
    p.product_name,
    r.treatment_id,
    t.treatment_name,
    r.package_type,
    r.units_returned,
    r.notes
   FROM returns r
     JOIN customers c ON c.id = r.customer_id
     JOIN products p ON p.id = r.product_id
     JOIN treatments t ON t.id = r.treatment_id
  WHERE r.user_id = auth.uid();
alter view public.v_customer_adjustment_report_returns owner to postgres;
grant all on public.v_customer_adjustment_report_returns to service_role;
grant INSERT on public.v_customer_adjustment_report_returns to anon;
grant SELECT on public.v_customer_adjustment_report_returns to anon;
grant UPDATE on public.v_customer_adjustment_report_returns to anon;
grant DELETE on public.v_customer_adjustment_report_returns to anon;
grant TRUNCATE on public.v_customer_adjustment_report_returns to anon;
grant REFERENCES on public.v_customer_adjustment_report_returns to anon;
grant TRIGGER on public.v_customer_adjustment_report_returns to anon;
grant INSERT on public.v_customer_adjustment_report_returns to authenticated;
grant SELECT on public.v_customer_adjustment_report_returns to authenticated;
grant UPDATE on public.v_customer_adjustment_report_returns to authenticated;
grant DELETE on public.v_customer_adjustment_report_returns to authenticated;
grant TRUNCATE on public.v_customer_adjustment_report_returns to authenticated;
grant REFERENCES on public.v_customer_adjustment_report_returns to authenticated;
grant TRIGGER on public.v_customer_adjustment_report_returns to authenticated;
create view public.v_customer_adjustment_report_summary with (security_invoker=true) as
 WITH ordered AS (
         SELECT o_1.user_id,
            o_1.season_year,
            o_1.customer_id,
            oi.product_id,
            oi.treatment_id,
            oi.package_type,
                CASE
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END AS early_pay_bucket,
            sum(oi.units)::integer AS units_ordered
           FROM orders o_1
             JOIN order_items oi ON oi.order_id = o_1.id
          WHERE o_1.user_id = auth.uid()
          GROUP BY o_1.user_id, o_1.season_year, o_1.customer_id, oi.product_id, oi.treatment_id, oi.package_type, (
                CASE
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), delivered AS (
         SELECT d_1.user_id,
            d_1.season_year,
            d_1.customer_id,
            d_1.product_id,
            d_1.treatment_id,
            d_1.package_type,
                CASE
                    WHEN d_1.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END AS early_pay_bucket,
            sum(d_1.units_delivered)::integer AS units_delivered
           FROM deliveries d_1
             LEFT JOIN order_items oi ON oi.id = d_1.order_item_id
             LEFT JOIN orders o_1 ON o_1.id = oi.order_id
          WHERE d_1.user_id = auth.uid()
          GROUP BY d_1.user_id, d_1.season_year, d_1.customer_id, d_1.product_id, d_1.treatment_id, d_1.package_type, (
                CASE
                    WHEN d_1.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), replanted AS (
         SELECT rp.user_id,
            rp.season_year,
            rp.customer_id,
            rp.product_id,
            rp.treatment_id,
            rp.package_type,
                CASE
                    WHEN rp.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END AS early_pay_bucket,
            sum(rp.units_replanted)::integer AS units_replanted
           FROM replants rp
             LEFT JOIN order_items oi ON oi.id = rp.order_item_id
             LEFT JOIN orders o_1 ON o_1.id = oi.order_id
          WHERE rp.user_id = auth.uid()
          GROUP BY rp.user_id, rp.season_year, rp.customer_id, rp.product_id, rp.treatment_id, rp.package_type, (
                CASE
                    WHEN rp.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), returned AS (
         SELECT r_1.user_id,
            r_1.season_year,
            r_1.customer_id,
            r_1.product_id,
            r_1.treatment_id,
            r_1.package_type,
                CASE
                    WHEN r_1.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END AS early_pay_bucket,
            sum(r_1.units_returned)::integer AS units_returned
           FROM returns r_1
             LEFT JOIN order_items oi ON oi.id = r_1.order_item_id
             LEFT JOIN orders o_1 ON o_1.id = oi.order_id
          WHERE r_1.user_id = auth.uid()
          GROUP BY r_1.user_id, r_1.season_year, r_1.customer_id, r_1.product_id, r_1.treatment_id, r_1.package_type, (
                CASE
                    WHEN r_1.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), keys AS (
         SELECT ordered.user_id,
            ordered.season_year,
            ordered.customer_id,
            ordered.product_id,
            ordered.treatment_id,
            ordered.package_type,
            ordered.early_pay_bucket
           FROM ordered
        UNION
         SELECT delivered.user_id,
            delivered.season_year,
            delivered.customer_id,
            delivered.product_id,
            delivered.treatment_id,
            delivered.package_type,
            delivered.early_pay_bucket
           FROM delivered
        UNION
         SELECT replanted.user_id,
            replanted.season_year,
            replanted.customer_id,
            replanted.product_id,
            replanted.treatment_id,
            replanted.package_type,
            replanted.early_pay_bucket
           FROM replanted
        UNION
         SELECT returned.user_id,
            returned.season_year,
            returned.customer_id,
            returned.product_id,
            returned.treatment_id,
            returned.package_type,
            returned.early_pay_bucket
           FROM returned
        )
 SELECT k.user_id,
    k.season_year,
    k.customer_id,
    c.customer_name,
    c.farm_name,
    k.product_id,
    p.product_name,
    k.treatment_id,
    t.treatment_name,
    k.package_type,
    k.early_pay_bucket,
    COALESCE(o.units_ordered, 0) AS units_ordered,
    COALESCE(d.units_delivered, 0) AS units_delivered,
    COALESCE(rep.units_replanted, 0) AS units_replanted,
    COALESCE(r.units_returned, 0) AS units_returned,
    COALESCE(o.units_ordered, 0) - COALESCE(d.units_delivered, 0) - COALESCE(rep.units_replanted, 0) + COALESCE(r.units_returned, 0) AS net_units,
    COALESCE(ch.is_completed, false) AS completed
   FROM keys k
     JOIN customers c ON c.id = k.customer_id
     JOIN products p ON p.id = k.product_id
     JOIN treatments t ON t.id = k.treatment_id
     LEFT JOIN ordered o ON o.user_id = k.user_id AND o.season_year = k.season_year AND o.customer_id = k.customer_id AND o.product_id = k.product_id AND o.treatment_id = k.treatment_id AND o.package_type = k.package_type AND o.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN delivered d ON d.user_id = k.user_id AND d.season_year = k.season_year AND d.customer_id = k.customer_id AND d.product_id = k.product_id AND d.treatment_id = k.treatment_id AND d.package_type = k.package_type AND d.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN replanted rep ON rep.user_id = k.user_id AND rep.season_year = k.season_year AND rep.customer_id = k.customer_id AND rep.product_id = k.product_id AND rep.treatment_id = k.treatment_id AND rep.package_type = k.package_type AND rep.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN returned r ON r.user_id = k.user_id AND r.season_year = k.season_year AND r.customer_id = k.customer_id AND r.product_id = k.product_id AND r.treatment_id = k.treatment_id AND r.package_type = k.package_type AND r.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN invoice_adjustment_checks ch ON ch.user_id = k.user_id AND ch.season_year = k.season_year AND ch.customer_id = k.customer_id AND ch.product_id = k.product_id AND ch.treatment_id = k.treatment_id AND ch.early_pay_bucket = k.early_pay_bucket
  WHERE COALESCE(p.crop, ''::text) <> 'packaging'::text;
alter view public.v_customer_adjustment_report_summary owner to postgres;
grant all on public.v_customer_adjustment_report_summary to service_role;
grant INSERT on public.v_customer_adjustment_report_summary to anon;
grant SELECT on public.v_customer_adjustment_report_summary to anon;
grant UPDATE on public.v_customer_adjustment_report_summary to anon;
grant DELETE on public.v_customer_adjustment_report_summary to anon;
grant TRUNCATE on public.v_customer_adjustment_report_summary to anon;
grant REFERENCES on public.v_customer_adjustment_report_summary to anon;
grant TRIGGER on public.v_customer_adjustment_report_summary to anon;
grant INSERT on public.v_customer_adjustment_report_summary to authenticated;
grant SELECT on public.v_customer_adjustment_report_summary to authenticated;
grant UPDATE on public.v_customer_adjustment_report_summary to authenticated;
grant DELETE on public.v_customer_adjustment_report_summary to authenticated;
grant TRUNCATE on public.v_customer_adjustment_report_summary to authenticated;
grant REFERENCES on public.v_customer_adjustment_report_summary to authenticated;
grant TRIGGER on public.v_customer_adjustment_report_summary to authenticated;
create view public.v_on_hand_inventory with (security_invoker=true) as
 WITH received AS (
         SELECT i.product_id,
            i.treatment_id,
            i.package_type,
            sum(i.units_received)::integer AS units_received
           FROM bayer_shipment_items i
          WHERE i.user_id = auth.uid()
          GROUP BY i.product_id, i.treatment_id, i.package_type
        ), delivered AS (
         SELECT d.product_id,
            d.treatment_id,
            d.package_type,
            sum(d.units_delivered)::integer AS units_delivered
           FROM deliveries d
          WHERE d.user_id = auth.uid()
          GROUP BY d.product_id, d.treatment_id, d.package_type
        ), replanted AS (
         SELECT rp.product_id,
            rp.treatment_id,
            rp.package_type,
            sum(rp.units_replanted)::integer AS units_replanted
           FROM replants rp
          WHERE rp.user_id = auth.uid()
          GROUP BY rp.product_id, rp.treatment_id, rp.package_type
        ), returned AS (
         SELECT r.product_id,
            r.treatment_id,
            r.package_type,
            sum(r.units_returned)::integer AS units_returned
           FROM returns r
          WHERE r.user_id = auth.uid()
          GROUP BY r.product_id, r.treatment_id, r.package_type
        ), staged AS (
         SELECT sdi.product_id,
            sdi.treatment_id,
            sdi.package_type,
            sum(sdi.units_staged)::integer AS units_staged
           FROM staged_delivery_items sdi
             JOIN staged_deliveries sd ON sd.id = sdi.staged_delivery_id
          WHERE sd.user_id = auth.uid() AND sd.status = 'in_progress'::text
          GROUP BY sdi.product_id, sdi.treatment_id, sdi.package_type
        ), keys AS (
         SELECT received.product_id,
            received.treatment_id,
            received.package_type
           FROM received
        UNION
         SELECT delivered.product_id,
            delivered.treatment_id,
            delivered.package_type
           FROM delivered
        UNION
         SELECT replanted.product_id,
            replanted.treatment_id,
            replanted.package_type
           FROM replanted
        UNION
         SELECT returned.product_id,
            returned.treatment_id,
            returned.package_type
           FROM returned
        UNION
         SELECT staged.product_id,
            staged.treatment_id,
            staged.package_type
           FROM staged
        )
 SELECT k.product_id,
    p.product_name,
    k.treatment_id,
    t.treatment_name,
    COALESCE(rc.units_received, 0) AS units_received,
    COALESCE(dv.units_delivered, 0) AS units_delivered,
    COALESCE(rpl.units_replanted, 0) AS units_replanted,
    COALESCE(rt.units_returned, 0) AS units_returned,
    COALESCE(rc.units_received, 0) - COALESCE(dv.units_delivered, 0) - COALESCE(rpl.units_replanted, 0) + COALESCE(rt.units_returned, 0) AS units_on_hand,
    k.package_type,
    COALESCE(sg.units_staged, 0) AS units_staged,
    COALESCE(rc.units_received, 0) - COALESCE(dv.units_delivered, 0) - COALESCE(rpl.units_replanted, 0) + COALESCE(rt.units_returned, 0) - COALESCE(sg.units_staged, 0) AS available_units
   FROM keys k
     JOIN products p ON p.id = k.product_id
     JOIN treatments t ON t.id = k.treatment_id
     LEFT JOIN received rc ON rc.product_id = k.product_id AND rc.treatment_id = k.treatment_id AND NOT rc.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN delivered dv ON dv.product_id = k.product_id AND dv.treatment_id = k.treatment_id AND NOT dv.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN replanted rpl ON rpl.product_id = k.product_id AND rpl.treatment_id = k.treatment_id AND NOT rpl.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN returned rt ON rt.product_id = k.product_id AND rt.treatment_id = k.treatment_id AND NOT rt.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN staged sg ON sg.product_id = k.product_id AND sg.treatment_id = k.treatment_id AND NOT sg.package_type IS DISTINCT FROM k.package_type;
alter view public.v_on_hand_inventory owner to postgres;
grant all on public.v_on_hand_inventory to service_role;
grant INSERT on public.v_on_hand_inventory to anon;
grant SELECT on public.v_on_hand_inventory to anon;
grant UPDATE on public.v_on_hand_inventory to anon;
grant DELETE on public.v_on_hand_inventory to anon;
grant TRUNCATE on public.v_on_hand_inventory to anon;
grant REFERENCES on public.v_on_hand_inventory to anon;
grant TRIGGER on public.v_on_hand_inventory to anon;
grant INSERT on public.v_on_hand_inventory to authenticated;
grant SELECT on public.v_on_hand_inventory to authenticated;
grant UPDATE on public.v_on_hand_inventory to authenticated;
grant DELETE on public.v_on_hand_inventory to authenticated;
grant TRUNCATE on public.v_on_hand_inventory to authenticated;
grant REFERENCES on public.v_on_hand_inventory to authenticated;
grant TRIGGER on public.v_on_hand_inventory to authenticated;
create view public.v_agent_bayer_shipments with (security_invoker=true) as
 SELECT shipment_id,
    shipment_date,
    season_year,
    shipment_number,
    shipment_item_id,
    product_id,
    product_name,
    crop,
    treatment_id,
    treatment_name,
    package_type,
    units_received,
    is_verified,
    verified_at,
    verified_by,
    created_at,
    updated_at
   FROM v_bayer_shipments;
alter view public.v_agent_bayer_shipments owner to postgres;
grant all on public.v_agent_bayer_shipments to service_role;
grant INSERT on public.v_agent_bayer_shipments to anon;
grant SELECT on public.v_agent_bayer_shipments to anon;
grant UPDATE on public.v_agent_bayer_shipments to anon;
grant DELETE on public.v_agent_bayer_shipments to anon;
grant TRUNCATE on public.v_agent_bayer_shipments to anon;
grant REFERENCES on public.v_agent_bayer_shipments to anon;
grant TRIGGER on public.v_agent_bayer_shipments to anon;
grant INSERT on public.v_agent_bayer_shipments to authenticated;
grant SELECT on public.v_agent_bayer_shipments to authenticated;
grant UPDATE on public.v_agent_bayer_shipments to authenticated;
grant DELETE on public.v_agent_bayer_shipments to authenticated;
grant TRUNCATE on public.v_agent_bayer_shipments to authenticated;
grant REFERENCES on public.v_agent_bayer_shipments to authenticated;
grant TRIGGER on public.v_agent_bayer_shipments to authenticated;
create view public.v_agent_customer_orders with (security_invoker=true) as
 SELECT user_id,
    order_item_id,
    order_id,
    season_year,
    order_date,
    customer_id,
    customer_name,
    farm_name,
    product_id,
    product_name,
    crop,
    treatment_id,
    treatment_name,
    package_type,
    units_ordered,
    early_pay,
    early_pay_pct,
    brand_grower_pct,
    retail_price_per_unit,
    brand_grower_discount_amount,
    tote_bulk_discount_amount,
    early_pay_discount_amount,
    line_total_after_all_discounts,
    break_even_price_per_unit,
    profit_per_unit,
    line_total_profit,
    order_created_at
   FROM v_agent_customer_current_season_orders;
alter view public.v_agent_customer_orders owner to postgres;
grant all on public.v_agent_customer_orders to service_role;
grant INSERT on public.v_agent_customer_orders to anon;
grant SELECT on public.v_agent_customer_orders to anon;
grant UPDATE on public.v_agent_customer_orders to anon;
grant DELETE on public.v_agent_customer_orders to anon;
grant TRUNCATE on public.v_agent_customer_orders to anon;
grant REFERENCES on public.v_agent_customer_orders to anon;
grant TRIGGER on public.v_agent_customer_orders to anon;
grant INSERT on public.v_agent_customer_orders to authenticated;
grant SELECT on public.v_agent_customer_orders to authenticated;
grant UPDATE on public.v_agent_customer_orders to authenticated;
grant DELETE on public.v_agent_customer_orders to authenticated;
grant TRUNCATE on public.v_agent_customer_orders to authenticated;
grant REFERENCES on public.v_agent_customer_orders to authenticated;
grant TRIGGER on public.v_agent_customer_orders to authenticated;
create view public.v_agent_order_fulfillment with (security_invoker=true) as
 SELECT season_year,
    customer_id,
    customer_name,
    farm_name,
    order_id,
    order_date,
    order_item_id,
    product_id,
    product_name,
    crop,
    treatment_id,
    treatment_name,
    package_type,
    ordered_units,
    delivered_units,
    returned_units,
    replanted_units,
    net_units,
    is_complete
   FROM v_delivery_customer_order_status;
alter view public.v_agent_order_fulfillment owner to postgres;
grant all on public.v_agent_order_fulfillment to service_role;
grant INSERT on public.v_agent_order_fulfillment to anon;
grant SELECT on public.v_agent_order_fulfillment to anon;
grant UPDATE on public.v_agent_order_fulfillment to anon;
grant DELETE on public.v_agent_order_fulfillment to anon;
grant TRUNCATE on public.v_agent_order_fulfillment to anon;
grant REFERENCES on public.v_agent_order_fulfillment to anon;
grant TRIGGER on public.v_agent_order_fulfillment to anon;
grant INSERT on public.v_agent_order_fulfillment to authenticated;
grant SELECT on public.v_agent_order_fulfillment to authenticated;
grant UPDATE on public.v_agent_order_fulfillment to authenticated;
grant DELETE on public.v_agent_order_fulfillment to authenticated;
grant TRUNCATE on public.v_agent_order_fulfillment to authenticated;
grant REFERENCES on public.v_agent_order_fulfillment to authenticated;
grant TRIGGER on public.v_agent_order_fulfillment to authenticated;
create view public.v_agent_staged_deliveries with (security_invoker=true) as
 SELECT staged_delivery_id,
    staged_delivery_item_id,
    customer_id,
    customer_name,
    farm_name,
    season_year,
    staged_date,
    notes,
    product_id,
    product_name,
    treatment_id,
    treatment_name,
    package_type,
    units_staged,
    created_at
   FROM v_staged_deliveries
  WHERE status = 'in_progress'::text;
alter view public.v_agent_staged_deliveries owner to postgres;
grant all on public.v_agent_staged_deliveries to service_role;
grant INSERT on public.v_agent_staged_deliveries to anon;
grant SELECT on public.v_agent_staged_deliveries to anon;
grant UPDATE on public.v_agent_staged_deliveries to anon;
grant DELETE on public.v_agent_staged_deliveries to anon;
grant TRUNCATE on public.v_agent_staged_deliveries to anon;
grant REFERENCES on public.v_agent_staged_deliveries to anon;
grant TRIGGER on public.v_agent_staged_deliveries to anon;
grant INSERT on public.v_agent_staged_deliveries to authenticated;
grant SELECT on public.v_agent_staged_deliveries to authenticated;
grant UPDATE on public.v_agent_staged_deliveries to authenticated;
grant DELETE on public.v_agent_staged_deliveries to authenticated;
grant TRUNCATE on public.v_agent_staged_deliveries to authenticated;
grant REFERENCES on public.v_agent_staged_deliveries to authenticated;
grant TRIGGER on public.v_agent_staged_deliveries to authenticated;
create view public.v_inventory_print_sheet with (security_invoker=true) as
 SELECT v.product_id,
    p.crop,
    v.product_name,
    v.treatment_id,
    v.treatment_name,
    v.package_type,
    v.units_on_hand,
    v.units_staged,
    v.available_units
   FROM v_on_hand_inventory v
     JOIN products p ON p.id = v.product_id
  WHERE v.treatment_name <> 'NO_TREATMENT'::text
  ORDER BY (
        CASE
            WHEN lower(p.crop) = 'corn'::text THEN 0
            ELSE 1
        END), v.product_name, v.treatment_name, v.package_type;
alter view public.v_inventory_print_sheet owner to postgres;
grant all on public.v_inventory_print_sheet to service_role;
grant INSERT on public.v_inventory_print_sheet to anon;
grant SELECT on public.v_inventory_print_sheet to anon;
grant UPDATE on public.v_inventory_print_sheet to anon;
grant DELETE on public.v_inventory_print_sheet to anon;
grant TRUNCATE on public.v_inventory_print_sheet to anon;
grant REFERENCES on public.v_inventory_print_sheet to anon;
grant TRIGGER on public.v_inventory_print_sheet to anon;
grant INSERT on public.v_inventory_print_sheet to authenticated;
grant SELECT on public.v_inventory_print_sheet to authenticated;
grant UPDATE on public.v_inventory_print_sheet to authenticated;
grant DELETE on public.v_inventory_print_sheet to authenticated;
grant TRUNCATE on public.v_inventory_print_sheet to authenticated;
grant REFERENCES on public.v_inventory_print_sheet to authenticated;
grant TRIGGER on public.v_inventory_print_sheet to authenticated;
create view public.v_agent_inventory with (security_invoker=true) as
 SELECT product_id,
    product_name,
    treatment_id,
    treatment_name,
    units_received,
    units_delivered,
    units_replanted,
    units_returned,
    units_on_hand,
    package_type,
    units_staged,
    available_units
   FROM v_on_hand_inventory;
alter view public.v_agent_inventory owner to postgres;
grant all on public.v_agent_inventory to service_role;
grant INSERT on public.v_agent_inventory to anon;
grant SELECT on public.v_agent_inventory to anon;
grant UPDATE on public.v_agent_inventory to anon;
grant DELETE on public.v_agent_inventory to anon;
grant TRUNCATE on public.v_agent_inventory to anon;
grant REFERENCES on public.v_agent_inventory to anon;
grant TRIGGER on public.v_agent_inventory to anon;
grant INSERT on public.v_agent_inventory to authenticated;
grant SELECT on public.v_agent_inventory to authenticated;
grant UPDATE on public.v_agent_inventory to authenticated;
grant DELETE on public.v_agent_inventory to authenticated;
grant TRUNCATE on public.v_agent_inventory to authenticated;
grant REFERENCES on public.v_agent_inventory to authenticated;
grant TRIGGER on public.v_agent_inventory to authenticated;
create view public.v_on_hand_inventory_wide with (security_invoker=true) as
 SELECT product_id,
    product_name,
    sum(
        CASE
            WHEN treatment_name = 'DIAMIDE'::text THEN available_units
            ELSE 0
        END) AS "DIAMIDE",
    sum(
        CASE
            WHEN treatment_name = 'Fung/Insect'::text THEN available_units
            ELSE 0
        END) AS "Fung/Insect",
    sum(
        CASE
            WHEN treatment_name = 'Fung/Insect/Ilevo'::text THEN available_units
            ELSE 0
        END) AS "Fung/Insect/Ilevo",
    sum(
        CASE
            WHEN treatment_name = 'Fung/Insect/Opt'::text THEN available_units
            ELSE 0
        END) AS "Fung/Insect/Opt",
    sum(
        CASE
            WHEN treatment_name = 'FUNGICIDE'::text THEN available_units
            ELSE 0
        END) AS "FUNGICIDE",
    sum(
        CASE
            WHEN treatment_name = 'FUNGICIDE OPTIMIZE'::text THEN available_units
            ELSE 0
        END) AS "FUNGICIDE OPTIMIZE",
    sum(
        CASE
            WHEN treatment_name = 'PONCHO'::text THEN available_units
            ELSE 0
        END) AS "PONCHO",
    sum(
        CASE
            WHEN treatment_name = 'Poncho/i-374'::text THEN available_units
            ELSE 0
        END) AS "Poncho/i-374"
   FROM v_on_hand_inventory v
  WHERE treatment_name <> 'NO_TREATMENT'::text
  GROUP BY product_id, product_name
  ORDER BY product_name;
alter view public.v_on_hand_inventory_wide owner to postgres;
grant all on public.v_on_hand_inventory_wide to service_role;
grant INSERT on public.v_on_hand_inventory_wide to anon;
grant SELECT on public.v_on_hand_inventory_wide to anon;
grant UPDATE on public.v_on_hand_inventory_wide to anon;
grant DELETE on public.v_on_hand_inventory_wide to anon;
grant TRUNCATE on public.v_on_hand_inventory_wide to anon;
grant REFERENCES on public.v_on_hand_inventory_wide to anon;
grant TRIGGER on public.v_on_hand_inventory_wide to anon;
grant INSERT on public.v_on_hand_inventory_wide to authenticated;
grant SELECT on public.v_on_hand_inventory_wide to authenticated;
grant UPDATE on public.v_on_hand_inventory_wide to authenticated;
grant DELETE on public.v_on_hand_inventory_wide to authenticated;
grant TRUNCATE on public.v_on_hand_inventory_wide to authenticated;
grant REFERENCES on public.v_on_hand_inventory_wide to authenticated;
grant TRIGGER on public.v_on_hand_inventory_wide to authenticated;
-- Keep future refreshes at SUM available, including negative balances.
create or replace function public.refresh_on_hand_inventory_wide_view() returns void language plpgsql security invoker set search_path=public,pg_catalog as $$
declare cols text;
begin
 -- Preserve existing API column order; append newly configured treatments.
 select string_agg(format('sum(case when treatment_name=%L then available_units else 0 end) as %I',name,name),', ' order by position,name) into cols
 from (
   select attname::text as name,attnum::integer as position from pg_attribute where attrelid='public.v_on_hand_inventory_wide'::regclass and attnum>2 and not attisdropped
   union all
   select treatment_name,100000 from public.treatments t where treatment_name<>'NO_TREATMENT' and not exists(select 1 from pg_attribute where attrelid='public.v_on_hand_inventory_wide'::regclass and attname=t.treatment_name and attnum>0 and not attisdropped)
 ) keys;
 execute format('create or replace view public.v_on_hand_inventory_wide with (security_invoker=true) as select product_id,product_name,%s from public.v_on_hand_inventory where treatment_name<>%L group by product_id,product_name order by product_name',cols,'NO_TREATMENT');
end $$;
revoke all on function public.refresh_on_hand_inventory_wide_view() from public,anon,authenticated;
-- Changed receipt facts invalidate prior verification; display-only changes do not.
create function public.ssim_receipt_reverify() returns trigger language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if (new.units_received,new.product_id,new.treatment_id,new.package_type) is distinct from (old.units_received,old.product_id,old.treatment_id,old.package_type) then
   new.is_verified=false; new.verified_at=null; new.verified_by=null;
 end if;
 return new;
end $$;
revoke all on function public.ssim_receipt_reverify() from public,anon,authenticated;
create trigger z_ssim_receipt_reverify before update on public.bayer_shipment_items for each row execute function public.ssim_receipt_reverify();
update ssim_size_audit.runs set controls_after=b.conservation from (with movement_links as (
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
) as conservation) b where run_id='seed-size-v1';
update ssim_size_audit.runs set post_consolidation_fingerprints=jsonb_build_object('bayer_shipment_items',(select jsonb_object_agg(id::text,md5(to_jsonb(r)::text)) from public.bayer_shipment_items r),'bayer_year_end_verifications',(select jsonb_object_agg(id::text,md5(to_jsonb(r)::text)) from public.bayer_year_end_verifications r)) where run_id='seed-size-v1';
do $$ begin if exists(select 1 from ssim_size_audit.runs where controls_before is distinct from controls_after) then raise exception 'Conservation assertion failed'; end if; if exists(select 1 from information_schema.columns where table_schema='public' and column_name in ('seed_size','seed_size_default')) then raise exception 'Active size columns remain'; end if; end $$;
notify pgrst,'reload schema';
commit;
