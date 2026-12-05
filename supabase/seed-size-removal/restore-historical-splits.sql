-- DESTRUCTIVE RECOVERY, NOT a normal rollback or a forward migration.
-- Execute only with separate explicit recovery authorization and an enforced write freeze.
-- This restores original receipt/year-end rows and historical size provenance. It does
-- NOT make the old application safe after new size-free transactions exist.
begin;
set local search_path=public,pg_catalog;
set local lock_timeout='10s';
lock table public.bayer_shipment_items,public.bayer_year_end_verifications in access exclusive mode;
do $$ declare tab text; expected jsonb; actual jsonb; begin
 if not (select frozen from ssim_size_audit.release_control where singleton) then raise exception 'Recovery requires an enforced freeze'; end if;
 foreach tab in array array['bayer_shipment_items','bayer_year_end_verifications'] loop
  select post_consolidation_fingerprints->tab into expected from ssim_size_audit.runs where run_id='seed-size-v1';
  execute format('select jsonb_object_agg(id::text,md5(to_jsonb(r)::text)) from public.%I r',tab) into actual;
  if actual is distinct from expected then raise exception 'Recovery refused: % changed after cutover; reconcile without overwriting new facts',tab; end if;
 end loop;
end $$;
alter table public.bayer_shipment_items add column seed_size text;
alter table public.bayer_year_end_verifications add column seed_size text;
alter table public.bayer_year_end_verifications alter column package_type drop not null;
alter table public.order_items add column seed_size text;
alter table public.deliveries add column seed_size text;
alter table public.returns add column seed_size text;
alter table public.replants add column seed_size text;
alter table public.staged_delivery_items add column seed_size text;
alter table public.products add column seed_size_default text;
-- Size-free views can remain while inspecting restored provenance under maintenance.
drop index public.bayer_shipment_items_unique_line_v4;
alter table public.bayer_year_end_verifications drop constraint bayer_year_end_verifications_unique;
-- Delete/reinsert is limited to the explicitly audited consolidation tables and retains every original ID.
delete from public.bayer_shipment_items;
delete from public.bayer_year_end_verifications;
insert into public.bayer_shipment_items select (jsonb_populate_record(null::public.bayer_shipment_items,original_row)).* from ssim_size_audit.facts where run_id='seed-size-v1' and source_table='bayer_shipment_items';
insert into public.bayer_year_end_verifications select (jsonb_populate_record(null::public.bayer_year_end_verifications,original_row)).* from ssim_size_audit.facts where run_id='seed-size-v1' and source_table='bayer_year_end_verifications';
do $$ declare tab text; col text; begin
 foreach tab in array array['order_items','deliveries','returns','replants','staged_delivery_items','products'] loop
  col=case when tab='products' then 'seed_size_default' else 'seed_size' end;
  -- New rows have no archived value and remain NULL. No fabricated backfill.
  execute format('update public.%I r set %I=a.original_value from ssim_size_audit.facts a where a.run_id=''seed-size-v1'' and a.source_table=$1 and a.original_id=r.id',tab,col) using tab;
 end loop;
end $$;
create unique index bayer_shipment_items_unique_line_v3 on public.bayer_shipment_items(shipment_id,product_id,treatment_id,coalesce(seed_size,''),coalesce(package_type,'bag'));
alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_unique unique nulls not distinct(user_id,season_year,product_id,treatment_id,seed_size,package_type);
do $$ begin
 if exists(select 1 from ssim_size_audit.facts a left join public.bayer_shipment_items r on r.id=a.original_id where a.source_table='bayer_shipment_items' and (r.id is null or to_jsonb(r) is distinct from a.original_row)) then raise exception 'Restored receipt provenance differs'; end if;
 if exists(select 1 from ssim_size_audit.facts a left join public.bayer_year_end_verifications r on r.id=a.original_id where a.source_table='bayer_year_end_verifications' and (r.id is null or to_jsonb(r) is distinct from a.original_row)) then raise exception 'Restored year-end provenance differs'; end if;
end $$;
notify pgrst,'reload schema';
-- Deliberately remain frozen; a recovery plan must decide the next compatible release.
commit;
