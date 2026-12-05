-- Phase 3: size-free bounded transactions. All application paths share these policies.
begin;
create schema ssim_internal;
revoke all on schema ssim_internal from public,anon,service_role;
grant usage on schema ssim_internal to authenticated;
create table ssim_internal.write_requests(
 user_id uuid not null default auth.uid() references auth.users(id),request_id uuid not null,
 operation text not null,payload_hash text not null,result jsonb not null,
 created_at timestamptz not null default now(),primary key(user_id,request_id));
alter table ssim_internal.write_requests enable row level security;
create policy own_requests on ssim_internal.write_requests to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
grant select,insert on ssim_internal.write_requests to authenticated;
revoke all on ssim_internal.write_requests from public,anon,service_role;

-- Internal row writer: closed table allowlist, column validation, immutable owner/ID/time.
-- Schema is intentionally absent from PostgREST's exposed schemas.
create function ssim_internal.put_row(p_table text,p_data jsonb,p_id uuid default null)
returns uuid language plpgsql security invoker set search_path=pg_catalog,public as $$
declare j jsonb; cols text; selected text; assignments text; row_id uuid; k text; old_row jsonb;
begin
 if auth.uid() is null or current_setting('ssim.write_contract',true) is distinct from 'size-free-v1' then raise exception 'Authenticated v1 transaction required' using errcode='42501'; end if;
 if p_table not in ('orders','order_items','delivery_headers','deliveries','returns','replants','bayer_shipments','bayer_shipment_items','bayer_year_end_verifications','staged_deliveries','staged_delivery_items') then raise exception 'Unsupported table'; end if;
 if jsonb_typeof(p_data)<>'object' then raise exception 'Object required'; end if;
 if p_data ?| array['user_id','created_at','updated_at','seed_size','seed_size_default'] then raise exception 'Immutable or obsolete field supplied'; end if;
 if p_id is not null then
  execute format('select to_jsonb(r) from public.%I r where id=$1 and user_id=auth.uid() for update',p_table) into old_row using p_id;
  if old_row is null then raise exception 'Record not found or outdated; refresh' using errcode='42501'; end if;
  if p_data ? 'id' and (p_data->>'id')::uuid<>p_id then raise exception 'ID mismatch'; end if;
 end if;
 row_id=coalesce(p_id,(p_data->>'id')::uuid,gen_random_uuid());
 j=p_data-'id';
 for k in select jsonb_object_keys(j) loop
  if not exists(select 1 from pg_attribute where attrelid=('public.'||p_table)::regclass and attname=k and attnum>0 and not attisdropped) then raise exception 'Unknown field %',k; end if;
 end loop;
 if p_id is null then j=j||jsonb_build_object('id',row_id,'user_id',auth.uid()); end if;
 select string_agg(format('%I',key),',' order by key),string_agg(format('x.%I',key),',' order by key),string_agg(format('%I=x.%I',key,key),',' order by key)
 into cols,selected,assignments from jsonb_object_keys(j) key;
 if p_id is null then
  execute format('insert into public.%I(%s) select %s from jsonb_populate_record(null::public.%I,$1) x',p_table,cols,selected,p_table) using j;
 elsif cols is not null then
  execute format('update public.%I r set %s from jsonb_populate_record(null::public.%I,$1) x where r.id=$2 and r.user_id=auth.uid()',p_table,assignments,p_table) using j,row_id;
 end if;
 return row_id;
end $$;
revoke all on function ssim_internal.put_row(text,jsonb,uuid) from public,anon,service_role;
grant execute on function ssim_internal.put_row(text,jsonb,uuid) to authenticated;

-- Validate every supplied FK under the caller's RLS, not merely the FK's existence.
create function ssim_internal.validate_links() returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
declare j jsonb=to_jsonb(new); o public.orders; i public.order_items; ref jsonb; tab text; key text;
begin
 if auth.uid() is null then return new; end if; -- Administrative migration session still passes the private gate.
 if new.user_id<>auth.uid() then raise exception 'Owner mismatch' using errcode='42501'; end if;
 if j->>'customer_id' is not null and not exists(select 1 from public.customers where id=(j->>'customer_id')::uuid and user_id=auth.uid()) then raise exception 'Customer not found' using errcode='42501'; end if;
 if j->>'order_id' is not null then
  select * into o from public.orders where id=(j->>'order_id')::uuid and user_id=auth.uid();
  if o.id is null or (j->>'customer_id' is not null and o.customer_id<>(j->>'customer_id')::uuid) or (j->>'season_year' is not null and o.season_year<>(j->>'season_year')::int) then raise exception 'Order scope mismatch' using errcode='42501'; end if;
 end if;
 if j->>'order_item_id' is not null then
  select * into i from public.order_items where id=(j->>'order_item_id')::uuid and user_id=auth.uid();
  if i.id is null or i.order_id is distinct from o.id or i.product_id<>(j->>'product_id')::uuid or i.treatment_id<>(j->>'treatment_id')::uuid or lower(i.package_type)<>lower(j->>'package_type') then raise exception 'Order item scope mismatch' using errcode='42501'; end if;
 end if;
 foreach key in array array['shipment_id','staged_delivery_id','delivery_header_id','original_delivery_id','original_return_id'] loop
  if j->>key is null then continue; end if;
  tab=case key when 'shipment_id' then 'bayer_shipments' when 'staged_delivery_id' then 'staged_deliveries' when 'delivery_header_id' then 'delivery_headers' when 'original_delivery_id' then 'deliveries' else 'returns' end;
  execute format('select to_jsonb(r) from public.%I r where id=$1 and user_id=auth.uid()',tab) into ref using (j->>key)::uuid;
  if ref is null then raise exception 'Source not found: %',key using errcode='42501'; end if;
  if ref->>'customer_id' is not null and j->>'customer_id' is not null and ref->>'customer_id'<>j->>'customer_id' then raise exception 'Source customer mismatch'; end if;
  if ref->>'season_year' is not null and j->>'season_year' is not null and ref->>'season_year'<>j->>'season_year' then raise exception 'Source season mismatch'; end if;
  if key in ('original_delivery_id','original_return_id') then
   if ref->>'product_id'<>j->>'product_id' or ref->>'treatment_id'<>j->>'treatment_id' or lower(ref->>'package_type')<>lower(j->>'package_type') or ref->>'order_item_id' is distinct from j->>'order_item_id' then raise exception 'Source item mismatch'; end if;
  end if;
 end loop;
 return new;
end $$;
revoke all on function ssim_internal.validate_links() from public,anon,service_role;
create trigger ssim_validate_links before insert or update on public.orders for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.order_items for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.delivery_headers for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.deliveries for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.returns for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.replants for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.bayer_shipments for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.bayer_shipment_items for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.bayer_year_end_verifications for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.staged_deliveries for each row execute function ssim_internal.validate_links();
create trigger ssim_validate_links before insert or update on public.staged_delivery_items for each row execute function ssim_internal.validate_links();

create function ssim_internal.allocate_movement(p_kind text,p_header jsonb,p_lines jsonb,p_header_id uuid default null)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public as $$
declare line jsonb; base jsonb; c record; oid uuid; iid uuid; selected_order_id uuid; source jsonb;
 remaining integer; take integer; balance bigint; ids jsonb='[]'; id uuid; unlinked integer=0;
 qty text; dt text; units integer;
begin
 if p_kind not in ('deliveries','returns','replants') then raise exception 'Invalid movement kind'; end if;
 qty=case p_kind when 'deliveries' then 'units_delivered' when 'returns' then 'units_returned' else 'units_replanted' end;
 dt=case p_kind when 'deliveries' then 'delivery_date' when 'returns' then 'return_date' else 'replant_date' end;
 if jsonb_array_length(p_lines)=0 then raise exception 'At least one line required'; end if;
 for line in select value from jsonb_array_elements(p_lines) loop
  remaining=(line->>qty)::integer;
  if remaining is null or remaining<=0 then raise exception 'Positive whole movement units required'; end if;
  if coalesce(line->>'package_type','') not in ('bag','tote') then raise exception 'Invalid package'; end if;
  -- Header owns customer/season/date; a line cannot change scope.
  if (line ? 'customer_id' and line->>'customer_id'<>p_header->>'customer_id') or (line ? 'season_year' and line->>'season_year'<>p_header->>'season_year') then raise exception 'Line/header mismatch'; end if;
  base=(line-array['order_id','order_item_id','source_delivery_id','unlinked','id',qty,'delivery_header_id'])||p_header;
  if p_kind='deliveries' then base=base||jsonb_build_object('delivery_header_id',p_header_id); end if;
  iid=(line->>'order_item_id')::uuid;
  selected_order_id=(line->>'order_id')::uuid;
  if selected_order_id is not null and not exists(select 1 from public.orders o join public.order_items i on i.order_id=o.id where o.id=selected_order_id and o.user_id=auth.uid() and o.customer_id=(p_header->>'customer_id')::uuid and o.season_year=(p_header->>'season_year')::int and i.product_id=(line->>'product_id')::uuid and i.treatment_id=(line->>'treatment_id')::uuid and lower(i.package_type)=line->>'package_type') then raise exception 'Selected order scope mismatch'; end if;
  if line->>'source_delivery_id' is not null then
   select to_jsonb(d) into source from public.deliveries d where d.id=(line->>'source_delivery_id')::uuid and d.user_id=auth.uid();
   if source is null or source->>'customer_id'<>p_header->>'customer_id' or source->>'season_year'<>p_header->>'season_year' or source->>'product_id'<>line->>'product_id' or source->>'treatment_id'<>line->>'treatment_id' or lower(source->>'package_type')<>line->>'package_type' then raise exception 'Return source mismatch'; end if;
   if (iid is not null and iid is distinct from (source->>'order_item_id')::uuid) or (selected_order_id is not null and selected_order_id is distinct from (source->>'order_id')::uuid) then raise exception 'Return order/source mismatch'; end if;
   iid=(source->>'order_item_id')::uuid;
   if iid is null then line=line||'{"unlinked":true}'::jsonb; end if;
  end if;
  -- Explicit original references constrain replant attribution, including NULL/unlinked history.
  if p_kind='replants' then
   for source in select to_jsonb(d) from public.deliveries d where d.id=(line->>'original_delivery_id')::uuid and d.user_id=auth.uid()
     union all select to_jsonb(r) from public.returns r where r.id=(line->>'original_return_id')::uuid and r.user_id=auth.uid() loop
    if source->>'customer_id'<>p_header->>'customer_id' or source->>'season_year'<>p_header->>'season_year' or source->>'product_id'<>line->>'product_id' or source->>'treatment_id'<>line->>'treatment_id' or lower(source->>'package_type')<>line->>'package_type' then raise exception 'Replant source mismatch'; end if;
    if iid is not null and iid is distinct from (source->>'order_item_id')::uuid then raise exception 'Replant order/source mismatch'; end if;
    iid=(source->>'order_item_id')::uuid;
    if iid is null then line=line||'{"unlinked":true}'::jsonb; end if;
   end loop;
  end if;
  if not coalesce((line->>'unlinked')::boolean,false) then
   for c in select i.id,i.order_id,i.units from public.order_items i join public.orders o on o.id=i.order_id
     where i.user_id=auth.uid() and o.user_id=auth.uid() and o.customer_id=(p_header->>'customer_id')::uuid and o.season_year=(p_header->>'season_year')::integer
     and i.product_id=(line->>'product_id')::uuid and i.treatment_id=(line->>'treatment_id')::uuid and lower(i.package_type)=line->>'package_type'
     and (iid is null or i.id=iid) and (selected_order_id is null or o.id=selected_order_id)
     order by (o.early_pay_pct>0) desc,o.order_date,o.created_at,o.id,i.id loop
    select coalesce((select sum(units_delivered) from public.deliveries where order_item_id=c.id),0)
      +coalesce((select sum(units_replanted) from public.replants where order_item_id=c.id),0)
      -coalesce((select sum(units_returned) from public.returns where order_item_id=c.id),0) into balance;
    if p_kind='returns' then
     -- Saved fulfillment always follows IDs, but new returnability also needs
     -- physical facts at the requested package/product/treatment/customer/season.
     -- Existing mispackaged historical links are preserved, never relabelled.
     select coalesce((select sum(units_delivered) from public.deliveries where order_item_id=c.id and user_id=auth.uid() and customer_id=(p_header->>'customer_id')::uuid and season_year=(p_header->>'season_year')::int and product_id=(line->>'product_id')::uuid and treatment_id=(line->>'treatment_id')::uuid and lower(package_type)=line->>'package_type'),0)
       +coalesce((select sum(units_replanted) from public.replants where order_item_id=c.id and user_id=auth.uid() and customer_id=(p_header->>'customer_id')::uuid and season_year=(p_header->>'season_year')::int and product_id=(line->>'product_id')::uuid and treatment_id=(line->>'treatment_id')::uuid and lower(package_type)=line->>'package_type'),0)
       -coalesce((select sum(units_returned) from public.returns where order_item_id=c.id and user_id=auth.uid() and customer_id=(p_header->>'customer_id')::uuid and season_year=(p_header->>'season_year')::int and product_id=(line->>'product_id')::uuid and treatment_id=(line->>'treatment_id')::uuid and lower(package_type)=line->>'package_type'),0) into balance;
    else balance=c.units-balance; end if;
    take=least(remaining,greatest(balance,0));
    if take>0 then
     id=ssim_internal.put_row(p_kind,base||jsonb_build_object(qty,take,'order_id',c.order_id,'order_item_id',c.id));
     ids=ids||jsonb_build_array(id);remaining=remaining-take;
    end if;
    exit when remaining=0;
   end loop;
   if iid is not null and not exists(select 1 from public.order_items i join public.orders o on o.id=i.order_id where i.id=iid and i.user_id=auth.uid() and o.customer_id=(p_header->>'customer_id')::uuid and o.season_year=(p_header->>'season_year')::int and i.product_id=(line->>'product_id')::uuid and i.treatment_id=(line->>'treatment_id')::uuid and lower(i.package_type)=line->>'package_type') then raise exception 'Selected order item mismatch'; end if;
  end if;
  if remaining>0 then
   -- An explicit linked original source cannot truthfully attach to an unlinked remainder.
   if p_kind='replants' and iid is not null and (line->>'original_delivery_id' is not null or line->>'original_return_id' is not null) then raise exception 'Replant exceeds selected source order balance'; end if;
   id=ssim_internal.put_row(p_kind,base||jsonb_build_object(qty,remaining,'order_id',null,'order_item_id',null));
   ids=ids||jsonb_build_array(id);unlinked=unlinked+1;
  end if;
 end loop;
 return jsonb_build_object('ids',ids,'unmatched_lines',unlinked,'header_id',p_header_id);
end $$;
revoke all on function ssim_internal.allocate_movement(text,jsonb,jsonb,uuid) from public,anon,service_role;
grant execute on function ssim_internal.allocate_movement(text,jsonb,jsonb,uuid) to authenticated;

create function public.ssim_write_v1(p_operation text,p_payload jsonb,p_request_id uuid)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public as $$
declare result jsonb; cached record; old_header jsonb; hdr jsonb; line jsonb; existing jsonb; entry record; rows jsonb; ids uuid[];
 v_id uuid; parent uuid; tab text; qty text; n integer; settled bigint; staged public.staged_deliveries; linked boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required' using errcode='42501'; end if;
 if p_request_id is null then raise exception 'Idempotency request ID required'; end if;
 if p_payload ? 'user_id' or p_payload ? 'owner_id' then raise exception 'Owner is derived from authentication'; end if;
 -- Small business app: serialize writes per owner, then lock every candidate item in stable order.
 -- Fresh statements after this lock observe committed balances under READ COMMITTED.
 perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text,0));
 select * into cached from ssim_internal.write_requests where user_id=auth.uid() and request_id=p_request_id;
 if found then
  if cached.operation<>p_operation or cached.payload_hash<>md5(p_payload::text) then raise exception 'Idempotency key reused for a different request'; end if;
  return cached.result;
 end if;
 perform set_config('ssim.write_contract','size-free-v1',true);
 perform i.id from public.order_items i where i.user_id=auth.uid() order by i.id for update;

 if p_operation in ('save_order','save_shipment','stage') then
  tab=case p_operation when 'save_order' then 'orders' when 'save_shipment' then 'bayer_shipments' else 'staged_deliveries' end;
  hdr=p_payload->'header';rows=p_payload->'items';
  if p_operation='stage' and hdr ?| array['status','converted_at'] then raise exception 'Stage status is managed by conversion/cancellation'; end if;
  parent=(p_payload->>'id')::uuid;
  if jsonb_typeof(rows)<>'array' or jsonb_array_length(rows)=0 then raise exception 'Items required'; end if;
  if parent is not null then
   execute format('select to_jsonb(r) from public.%I r where id=$1 and user_id=auth.uid() for update',tab) into existing using parent;
   if existing is null then raise exception 'Header not found' using errcode='42501'; end if;
   old_header=existing;
   if p_operation='stage' then raise exception 'Staged item editing is not supported; cancel and recreate'; end if;
   if p_operation='save_order' and ((existing->>'customer_id' is distinct from hdr->>'customer_id') or (existing->>'season_year' is distinct from hdr->>'season_year')) and
    exists(select 1 from public.order_items i where i.order_id=parent and (exists(select 1 from public.deliveries where order_item_id=i.id) or exists(select 1 from public.returns where order_item_id=i.id) or exists(select 1 from public.replants where order_item_id=i.id))) then raise exception 'Linked order customer/season cannot change'; end if;
  end if;
  parent=ssim_internal.put_row(tab,hdr,parent);
  tab=case p_operation when 'save_order' then 'order_items' when 'save_shipment' then 'bayer_shipment_items' else 'staged_delivery_items' end;
  ids=array[]::uuid[];
  for line in select value from jsonb_array_elements(rows) loop
   if p_operation='save_shipment' and line ?| array['is_verified','verified_by','verified_at'] then raise exception 'Use the verification action'; end if;
   v_id=(line->>'id')::uuid;
   -- An edit must explicitly identify retained rows. Unknown IDs require new_item=true.
   if p_payload->>'id' is not null and v_id is null then raise exception 'Item ID required for edits; refresh the form'; end if;
   if v_id=any(ids) then raise exception 'Duplicate item ID'; end if;
   existing=null;
   if v_id is not null then
    execute format('select to_jsonb(r) from public.%I r where id=$1 and user_id=auth.uid() for update',tab) into existing using v_id;
   end if;
   if existing is not null and existing->>(case p_operation when 'save_order' then 'order_id' when 'save_shipment' then 'shipment_id' else 'staged_delivery_id' end)<>parent::text then raise exception 'Item belongs to another header'; end if;
   if p_payload->>'id' is not null and existing is null and not coalesce((line->>'new_item')::boolean,false) then raise exception 'Unknown or stale item ID; refresh'; end if;
   if p_operation='save_order' and existing is not null then
    select exists(select 1 from public.deliveries where order_item_id=v_id) or exists(select 1 from public.returns where order_item_id=v_id) or exists(select 1 from public.replants where order_item_id=v_id) into linked;
    if linked and (existing->>'product_id' is distinct from line->>'product_id' or existing->>'treatment_id' is distinct from line->>'treatment_id' or existing->>'package_type' is distinct from line->>'package_type') then raise exception 'Cannot change product, treatment or package on a linked order item'; end if;
    select coalesce((select sum(units_delivered) from public.deliveries where order_item_id=v_id),0)+coalesce((select sum(units_replanted) from public.replants where order_item_id=v_id),0)-coalesce((select sum(units_returned) from public.returns where order_item_id=v_id),0) into settled;
    if (line->>'units')::int<settled then raise exception 'Quantity is below settled fulfillment'; end if;
   end if;
   line=(line-'new_item')||jsonb_build_object(case p_operation when 'save_order' then 'order_id' when 'save_shipment' then 'shipment_id' else 'staged_delivery_id' end,parent);
   v_id=ssim_internal.put_row(tab,line,case when existing is not null then v_id else null end);ids=array_append(ids,v_id);
  end loop;
  if p_operation='save_order' then
   if exists(select 1 from public.order_items i where i.order_id=parent and not(i.id=any(ids)) and (exists(select 1 from public.deliveries where order_item_id=i.id) or exists(select 1 from public.returns where order_item_id=i.id) or exists(select 1 from public.replants where order_item_id=i.id))) then raise exception 'Cannot remove an item with linked movements'; end if;
   delete from public.order_items where order_id=parent and not(id=any(ids));
   update public.orders o set total_units=x.units, subtotal_before_discounts=x.before_discounts,
    brand_grower_discount_total=x.brand, tote_bulk_discount_total=x.tote,
    subtotal_after_discounts_before_early_pay=x.before_early,early_pay_discount_total=x.early,
    total_after_all_discounts=x.total,total_profit=x.profit,avg_profit_per_unit=case when x.profit=(old_header->>'total_profit')::numeric and x.units=(old_header->>'total_units')::int then (old_header->>'avg_profit_per_unit')::numeric else round(x.profit/nullif(x.units,0),2) end
   from(select sum(units)::integer units,sum(line_subtotal_before_discounts) before_discounts,sum(brand_grower_discount_amount) brand,sum(tote_bulk_discount_amount) tote,sum(line_total_after_discounts_before_early_pay) before_early,sum(early_pay_discount_amount) early,sum(line_total_after_all_discounts) total,sum(total_profit) profit from public.order_items where order_id=parent)x where o.id=parent;
  elsif p_operation='save_shipment' then
   delete from public.bayer_shipment_items where shipment_id=parent and not(id=any(ids));
  end if;
  result=jsonb_build_object('id',parent,'ids',to_jsonb(ids),'itemCount',cardinality(ids));
 elsif p_operation='movement' then
  tab=p_payload->>'kind';hdr=p_payload->'header';parent=null;
  if tab='deliveries' then parent=ssim_internal.put_row('delivery_headers',hdr); end if;
  result=ssim_internal.allocate_movement(tab,hdr,p_payload->'lines',parent);
 elsif p_operation='convert' then
  select * into staged from public.staged_deliveries where id=(p_payload->>'id')::uuid and user_id=auth.uid() for update;
  if staged.id is null then raise exception 'Staging not found' using errcode='42501'; end if;
  if staged.status='converted' then
   select r.result into result from ssim_internal.write_requests r where r.user_id=auth.uid() and r.operation='convert' and r.result->>'staged_delivery_id'=staged.id::text limit 1;
   if result is null then raise exception 'Already converted; check deliveries'; end if;
  elsif staged.status<>'in_progress' then raise exception 'Staging is cancelled';
  else
   hdr=jsonb_build_object('customer_id',staged.customer_id,'season_year',staged.season_year,'delivery_date',staged.staged_date,'notes',staged.notes);
   parent=ssim_internal.put_row('delivery_headers',hdr);
   select jsonb_agg(jsonb_build_object('product_id',product_id,'treatment_id',treatment_id,'package_type',package_type,'units_delivered',units_staged) order by sdi.id) into rows from public.staged_delivery_items sdi where staged_delivery_id=staged.id and user_id=auth.uid();
   if rows is null then raise exception 'Staging has no items'; end if;
   result=ssim_internal.allocate_movement('deliveries',hdr,rows,parent);
   update public.staged_deliveries set status='converted',converted_at=now() where id=staged.id;
   result=result||jsonb_build_object('staged_delivery_id',staged.id,'converted_at',now());
  end if;
 elsif p_operation='cancel' then
  select * into staged from public.staged_deliveries where id=(p_payload->>'id')::uuid and user_id=auth.uid() for update;
  if staged.id is null or staged.status='converted' then raise exception 'Active staging not found'; end if;
  update public.staged_deliveries set status='cancelled' where id=staged.id;
  result=jsonb_build_object('id',staged.id);
 elsif p_operation='verify_receipt' then
  v_id=ssim_internal.put_row('bayer_shipment_items',jsonb_build_object('is_verified',(p_payload->>'verified')::boolean),(p_payload->>'id')::uuid);
  result=jsonb_build_object('id',v_id);
 elsif p_operation='verify_yearend' then
  hdr=p_payload-'verified';hdr=hdr||jsonb_build_object('is_verified',(p_payload->>'verified')::boolean);
  select v.id into v_id from public.bayer_year_end_verifications v where user_id=auth.uid() and season_year=(hdr->>'season_year')::int and product_id=(hdr->>'product_id')::uuid and treatment_id=(hdr->>'treatment_id')::uuid and package_type=hdr->>'package_type' for update;
  if v_id is null and (p_payload->>'verified')::boolean then hdr=hdr||jsonb_build_object('verified_at',now(),'verified_by',auth.uid()); end if;
  v_id=ssim_internal.put_row('bayer_year_end_verifications',hdr,v_id);result=jsonb_build_object('id',v_id);
 elsif p_operation='delete_entity' then
  tab=p_payload->>'table';v_id=(p_payload->>'id')::uuid;
  if tab not in ('orders','bayer_shipments','deliveries','returns','replants') then raise exception 'Unsupported deletion'; end if;
  execute format('delete from public.%I where id=$1 and user_id=auth.uid()',tab) using v_id;
  get diagnostics n=row_count;
  if n<>1 then raise exception 'Record not found; refresh' using errcode='42501'; end if;
  result=jsonb_build_object('id',v_id);
 elsif p_operation='edit_movements' then
  tab=p_payload->>'kind';
  if tab not in ('deliveries','returns','replants') then raise exception 'Unsupported movement edit'; end if;
  parent=(p_payload->>'header_id')::uuid;
  if parent is not null then
   v_id=ssim_internal.put_row('delivery_headers',p_payload->'header',parent);
  end if;
  for line in select value from jsonb_array_elements(coalesce(p_payload->'deletes','[]')) loop
   execute format('select to_jsonb(r) from public.%I r where id=$1 and user_id=auth.uid() for update',tab) into existing using (line#>>'{}')::uuid;
   if existing is null or (parent is not null and (existing->>'delivery_header_id')::uuid is distinct from parent) then raise exception 'Group row not found'; end if;
   execute format('delete from public.%I where id=$1 and user_id=auth.uid()',tab) using (line#>>'{}')::uuid;
  end loop;
  for line in select value from jsonb_array_elements(coalesce(p_payload->'updates','[]')) loop
   execute format('select to_jsonb(r) from public.%I r where id=$1 and user_id=auth.uid() for update',tab) into existing using (line->>'id')::uuid;
   if existing is null or (parent is not null and (existing->>'delivery_header_id')::uuid is distinct from parent) then raise exception 'Group row not found'; end if;
   -- Keep recorded links and scope. A reconciled reassignment requires a separate explicit workflow.
   if existing->>'order_item_id' is not null and ((line->'data'->>'product_id' is distinct from existing->>'product_id') or (line->'data'->>'treatment_id' is distinct from existing->>'treatment_id') or (line->'data'->>'package_type' is distinct from existing->>'package_type') or (line->'data'->>'customer_id' is distinct from existing->>'customer_id')) then raise exception 'Cannot reidentify a linked movement'; end if;
   v_id=ssim_internal.put_row(tab,line->'data',(line->>'id')::uuid);
   if existing->>'order_item_id' is not null then
    select coalesce((select sum(units_delivered) from public.deliveries where order_item_id=(existing->>'order_item_id')::uuid),0)+coalesce((select sum(units_replanted) from public.replants where order_item_id=(existing->>'order_item_id')::uuid),0)-coalesce((select sum(units_returned) from public.returns where order_item_id=(existing->>'order_item_id')::uuid),0) into settled;
    if settled<0 or settled>(select units from public.order_items where id=(existing->>'order_item_id')::uuid) then raise exception 'Edit exceeds linked movement balance'; end if;
   end if;
  end loop;
  rows=coalesce(p_payload->'inserts','[]');
  if jsonb_array_length(rows)>0 then
   hdr=p_payload->'header';result=ssim_internal.allocate_movement(tab,hdr,rows,parent);
  else result='{}'; end if;
 else raise exception 'Unsupported operation %',p_operation;
 end if;
 insert into ssim_internal.write_requests(user_id,request_id,operation,payload_hash,result) values(auth.uid(),p_request_id,p_operation,md5(p_payload::text),result);
 return result;
end $$;
revoke all on function public.ssim_write_v1(text,jsonb,uuid) from public,anon,service_role;
grant execute on function public.ssim_write_v1(text,jsonb,uuid) to authenticated;
-- Receipt quantity/grain changes invalidate the related verified year-end fact.
-- This runs only after the historical consolidation, preserving its archived provenance.
create function ssim_internal.invalidate_receipt_yearend() returns trigger
language plpgsql security invoker set search_path=pg_catalog,public as $$
declare old_row jsonb; new_row jsonb; key jsonb; yr integer;
begin
 if TG_OP<>'INSERT' then old_row=to_jsonb(old); end if;
 if TG_OP<>'DELETE' then new_row=to_jsonb(new); end if;
 if TG_OP='UPDATE' and (old_row->'units_received',old_row->'product_id',old_row->'treatment_id',old_row->'package_type',old_row->'shipment_id') is not distinct from (new_row->'units_received',new_row->'product_id',new_row->'treatment_id',new_row->'package_type',new_row->'shipment_id') then return new; end if;
 for key in select value from jsonb_array_elements(jsonb_build_array(old_row,new_row)) where value<>'null'::jsonb loop
  select season_year into yr from public.bayer_shipments where id=(key->>'shipment_id')::uuid;
  update public.bayer_year_end_verifications set is_verified=false
   where user_id=(key->>'user_id')::uuid and season_year=yr and product_id=(key->>'product_id')::uuid and treatment_id=(key->>'treatment_id')::uuid and package_type=key->>'package_type' and is_verified;
 end loop;
 if TG_OP='DELETE' then return old; end if;
 return new;
end $$;
revoke all on function ssim_internal.invalidate_receipt_yearend() from public,anon,authenticated,service_role;
create trigger ssim_receipt_yearend after insert or update or delete on public.bayer_shipment_items for each row execute function ssim_internal.invalidate_receipt_yearend();
create function ssim_internal.invalidate_shipment_season() returns trigger
language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
 if new.season_year<>old.season_year then
  update public.bayer_year_end_verifications v set is_verified=false where v.user_id=new.user_id and v.season_year in (old.season_year,new.season_year) and v.is_verified and exists(select 1 from public.bayer_shipment_items i where i.shipment_id=new.id and i.product_id=v.product_id and i.treatment_id=v.treatment_id and i.package_type=v.package_type);
  update public.bayer_shipment_items set is_verified=false where shipment_id=new.id and is_verified;
 end if;
 return new;
end $$;
revoke all on function ssim_internal.invalidate_shipment_season() from public,anon,authenticated,service_role;
create trigger ssim_shipment_season after update of season_year on public.bayer_shipments for each row execute function ssim_internal.invalidate_shipment_season();

-- Preserve the SQL fallback's invoker/RLS/budget contract and prevent the new
-- transaction/internal entry points from being invoked through a SELECT expression.
create or replace function public.execute_agent_readonly_query(p_sql text) returns json
language plpgsql security invoker set search_path=public,pg_catalog as $$
declare result json;
begin
 if lower(ltrim(p_sql)) not like 'select%' and lower(ltrim(p_sql)) not like 'with%' then raise exception 'Only SELECT queries are permitted'; end if;
 if p_sql ~* '(ssim_|set_config)' then raise exception 'Write/internal functions are not permitted in read-only queries'; end if;
 set local statement_timeout='5000';
 execute format('select coalesce(json_agg(row_to_json(q)),''[]''::json) from (%s) q',p_sql) into result;
 return result;
end $$;
notify pgrst,'reload schema';
commit;
