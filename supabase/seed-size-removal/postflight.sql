-- READ ONLY. Administrative conservation and structural checks; authenticated API tests are separate.
begin read only;
select current_database(),current_user;
select run_id,started_at,controls_before,controls_after,controls_before=controls_after as conserved from ssim_size_audit.runs;
select source_table,count(*) as archived,count(survivor_id) as mapped,count(distinct survivor_id) as survivors from ssim_size_audit.facts group by 1 order by 1;
select table_name,column_name from information_schema.columns where table_schema='public' and column_name in ('seed_size','seed_size_default');
select indexname,indexdef from pg_indexes where schemaname='public' and indexdef ilike '%seed_size%';
select t.tgrelid::regclass,t.tgname from pg_trigger t join pg_class c on c.oid=t.tgrelid where c.relnamespace='public'::regnamespace and t.tgname ilike '%seed_size%';
select relname,reloptions,relacl from pg_class where relnamespace='public'::regnamespace and relkind='v' order by relname;
select n.nspname,c.relname,c.relrowsecurity,c.relacl from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('ssim_size_audit','ssim_internal') and c.relkind='r' order by 1,2;
select role_name,has_schema_privilege(role_name,'ssim_size_audit','usage') as archive_schema_access,has_table_privilege(role_name,'ssim_size_audit.facts','select') as archive_read,has_function_privilege(role_name,'public.ssim_write_v1(text,jsonb,uuid)','execute') as write_rpc from (values ('anon'),('authenticated'),('service_role')) roles(role_name);
select prosecdef,proconfig,proacl from pg_proc where oid='public.ssim_write_v1(text,jsonb,uuid)'::regprocedure;
select shipment_id,product_id,treatment_id,package_type,count(*) from bayer_shipment_items group by 1,2,3,4 having count(*)>1;
select user_id,season_year,product_id,treatment_id,package_type,count(*) from bayer_year_end_verifications group by 1,2,3,4,5 having count(*)>1;
\ir conservation.sql
commit;
