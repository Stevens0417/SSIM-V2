-- Synthetic bootstrap generated from production catalog definitions; NO production rows.

-- Apply only to the dedicated local Supabase target, never production.

set search_path=public,extensions;

CREATE OR REPLACE FUNCTION public.refresh_on_hand_inventory_wide_view()
 RETURNS void
 LANGUAGE plpgsql
AS $function$
declare
  cols text;
  sql  text;
begin
  /*
    Build columns like:
      max(case when treatment_name='PONCHO' then units_on_hand end) as "PONCHO",
      ...
  */
  select string_agg(
    format(
      'max(case when t.treatment_name = %L then v.units_on_hand else null end) as %I',
      t.treatment_name,
      t.treatment_name
    ),
    ', '
    order by t.treatment_name
  )
  into cols
  from public.treatments t;

  sql := format($fmt$
    create or replace view public.v_on_hand_inventory_wide as
    select
      v.product_id,
      v.product_name,
      %s
    from public.v_on_hand_inventory v
    join public.treatments t on t.id = v.treatment_id
    group by v.product_id, v.product_name
    order by v.product_name;
  $fmt$, cols);

  execute sql;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_user_id_from_auth()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.user_id is null then
    new.user_id := auth.uid();
  end if;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_order_item_user_id()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.user_id is null then
    select o.user_id into new.user_id
    from public.orders o
    where o.id = new.order_id;
  end if;

  if new.user_id is null then
    new.user_id := auth.uid();
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_child_user_id()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare v_user uuid;
begin
  if new.user_id is not null then
    return new;
  end if;

  if new.order_id is not null then
    select o.user_id into v_user from public.orders o where o.id = new.order_id;
  end if;

  if v_user is null and new.customer_id is not null then
    select c.user_id into v_user from public.customers c where c.id = new.customer_id;
  end if;

  if v_user is null then
    v_user := auth.uid();
  end if;

  new.user_id := v_user;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_bayer_shipment_item_user_id()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.user_id is null then
    select s.user_id into new.user_id
    from public.bayer_shipments s
    where s.id = new.shipment_id;
  end if;

  if new.user_id is null then
    new.user_id := auth.uid();
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.execute_agent_readonly_query(p_sql text)
 RETURNS json
 LANGUAGE plpgsql
AS $function$
declare
  v_result json;
begin
  -- Reject anything that isn't a SELECT or WITH statement.
  -- TypeScript is the primary validator; this is a last-resort
  -- db-level check in case the validator has a gap.
  if lower(ltrim(p_sql)) not like 'select%'
     and lower(ltrim(p_sql)) not like 'with%'
  then
    raise exception 'Only SELECT queries are permitted';
  end if;

  -- 5-second budget per query — prevents runaway model output
  set local statement_timeout = '5000';

  execute format(
    'select coalesce(json_agg(row_to_json(q)), ''[]''::json) from (%s) q',
    p_sql
  ) into v_result;

  return v_result;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.validate_required_seed_size_for_corn()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_crop text;
begin
  -- Only enforce when a product_id is present
  if NEW.product_id is null then
    return NEW;
  end if;

  select lower(coalesce(crop, ''))
  into   v_crop
  from   public.products
  where  id = NEW.product_id;

  if v_crop = 'corn' and trim(coalesce(NEW.seed_size, '')) = '' then
    raise exception 'Seed size is required for corn products.'
      using errcode = 'check_violation',
            hint    = 'Provide a seed_size value (AR, AR2, AF, AF2, or P26) for corn products.';
  end if;

  return NEW;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_bayer_shipment_item_verified_meta()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  -- When switching false -> true
  if (new.is_verified is true) and (coalesce(old.is_verified,false) is false) then
    new.verified_at := now();
    new.verified_by := auth.uid();
  end if;

  -- When switching true -> false
  if (new.is_verified is false) and (coalesce(old.is_verified,false) is true) then
    new.verified_at := null;
    new.verified_by := null;
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_agent_threads_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_year_end_verification_meta()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.is_verified is distinct from old.is_verified then
    if new.is_verified = true then
      new.verified_at := now();
      new.verified_by := auth.uid();
    else
      new.verified_at := null;
      new.verified_by := null;
    end if;
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$
;

create table public.customers (
 "id" uuid default gen_random_uuid() not null,
 "customer_name" text not null,
 "farm_name" text,
 "tsa_number" text,
 "address" text not null,
 "city" text not null,
 "province" text not null,
 "postal_code" text not null,
 "phone_number" text not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null
);

create table public.order_items (
 "id" uuid default gen_random_uuid() not null,
 "order_id" uuid not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "seed_size" text,
 "package_type" text not null,
 "units" int4 not null,
 "retail_price_per_unit" numeric(12,2) not null,
 "tote_bulk_discount_per_unit" numeric(12,2) default 0 not null,
 "line_subtotal_before_discounts" numeric(12,2) default 0 not null,
 "brand_grower_discount_amount" numeric(12,2) default 0 not null,
 "tote_bulk_discount_amount" numeric(12,2) default 0 not null,
 "line_total_after_discounts_before_early_pay" numeric(12,2) default 0 not null,
 "early_pay_discount_amount" numeric(12,2) default 0 not null,
 "line_total_after_all_discounts" numeric(12,2) default 0 not null,
 "break_even_price_per_unit" numeric(12,2) default 0 not null,
 "profit_per_unit" numeric(12,2) default 0 not null,
 "total_profit" numeric(12,2) default 0 not null,
 "created_at" timestamptz default now() not null,
 "user_id" uuid not null
);

create table public.invoice_adjustment_checks (
 "season_year" int4 not null,
 "customer_id" uuid not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "early_pay_bucket" text not null,
 "is_completed" bool default false not null,
 "completed_at" timestamptz,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null
);

create table public.treatments (
 "id" uuid default gen_random_uuid() not null,
 "treatment_name" text not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null
);

create table public.pricing (
 "id" uuid default gen_random_uuid() not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "pricing_year" int4 not null,
 "retail_price" numeric(12,2) not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "season_year" int4 not null
);

create table public.products (
 "id" uuid default gen_random_uuid() not null,
 "product_name" text not null,
 "crop" text not null,
 "chu" int4 not null,
 "seed_trait" text not null,
 "seed_size_default" text,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null
);

create table public.deliveries (
 "id" uuid default gen_random_uuid() not null,
 "delivery_date" date not null,
 "season_year" int4 not null,
 "customer_id" uuid not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "units_delivered" int4 not null,
 "order_id" uuid,
 "order_item_id" uuid,
 "notes" text,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null,
 "seed_size" text,
 "package_type" text not null,
 "delivery_header_id" uuid
);

create table public.orders (
 "id" uuid default gen_random_uuid() not null,
 "order_date" date not null,
 "customer_id" uuid not null,
 "brand_grower_pct" numeric(6,3) default 0 not null,
 "early_pay_pct" numeric(6,3) default 0 not null,
 "subtotal_before_discounts" numeric(12,2) default 0 not null,
 "brand_grower_discount_total" numeric(12,2) default 0 not null,
 "tote_bulk_discount_total" numeric(12,2) default 0 not null,
 "subtotal_after_discounts_before_early_pay" numeric(12,2) default 0 not null,
 "early_pay_discount_total" numeric(12,2) default 0 not null,
 "total_after_all_discounts" numeric(12,2) default 0 not null,
 "total_profit" numeric(12,2) default 0 not null,
 "avg_profit_per_unit" numeric(12,4) default 0 not null,
 "total_units" int4 default 0 not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "season_year" int4 not null,
 "user_id" uuid not null,
 "notes" text
);

create table public.replants (
 "id" uuid default gen_random_uuid() not null,
 "replant_date" date not null,
 "season_year" int4 not null,
 "customer_id" uuid not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "units_replanted" int4 not null,
 "order_id" uuid,
 "order_item_id" uuid,
 "original_delivery_id" uuid,
 "original_return_id" uuid,
 "replant_reason" text,
 "notes" text,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null,
 "seed_size" text,
 "package_type" text not null
);

create table public.bayer_shipments (
 "id" uuid default gen_random_uuid() not null,
 "shipment_date" date not null,
 "shipment_number" text not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null,
 "season_year" int4 not null
);

create table public.bayer_shipment_items (
 "id" uuid default gen_random_uuid() not null,
 "shipment_id" uuid not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "units_received" int4 not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null,
 "is_verified" bool default false not null,
 "verified_at" timestamptz,
 "verified_by" uuid,
 "seed_size" text,
 "package_type" text not null
);

create table public.returns (
 "id" uuid default gen_random_uuid() not null,
 "return_date" date not null,
 "season_year" int4 not null,
 "customer_id" uuid not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "units_returned" int4 not null,
 "order_id" uuid,
 "order_item_id" uuid,
 "notes" text,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "user_id" uuid not null,
 "seed_size" text,
 "package_type" text not null
);

create table public.agent_threads (
 "id" uuid default gen_random_uuid() not null,
 "user_id" uuid default auth.uid() not null,
 "title" text,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null
);

create table public.agent_tool_calls (
 "id" uuid default gen_random_uuid() not null,
 "thread_id" uuid not null,
 "message_id" uuid,
 "user_id" uuid default auth.uid() not null,
 "tool_name" text not null,
 "input_json" jsonb,
 "output_json" jsonb,
 "status" text default 'success'::text not null,
 "error_message" text,
 "created_at" timestamptz default now() not null
);

create table public.agent_messages (
 "id" uuid default gen_random_uuid() not null,
 "thread_id" uuid not null,
 "user_id" uuid default auth.uid() not null,
 "role" text not null,
 "content" text not null,
 "created_at" timestamptz default now() not null,
 "metadata" jsonb
);

create table public.delivery_headers (
 "id" uuid default gen_random_uuid() not null,
 "user_id" uuid default auth.uid() not null,
 "customer_id" uuid not null,
 "delivery_date" date not null,
 "season_year" int4 not null,
 "notes" text,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null
);

create table public.staged_deliveries (
 "id" uuid default gen_random_uuid() not null,
 "user_id" uuid default auth.uid() not null,
 "customer_id" uuid not null,
 "season_year" int4 not null,
 "staged_date" date not null,
 "notes" text,
 "status" text default 'in_progress'::text not null,
 "converted_at" timestamptz,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null
);

create table public.staged_delivery_items (
 "id" uuid default gen_random_uuid() not null,
 "staged_delivery_id" uuid not null,
 "user_id" uuid default auth.uid() not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "seed_size" text,
 "package_type" text default 'bag'::text not null,
 "units_staged" int4 not null,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null
);

create table public.bayer_year_end_verifications (
 "id" uuid default gen_random_uuid() not null,
 "user_id" uuid not null,
 "season_year" int4 not null,
 "product_id" uuid not null,
 "treatment_id" uuid not null,
 "is_verified" bool default false not null,
 "verified_at" timestamptz,
 "verified_by" uuid,
 "created_at" timestamptz default now() not null,
 "updated_at" timestamptz default now() not null,
 "seed_size" text,
 "package_type" text
);

alter table public.customers add constraint customers_pkey PRIMARY KEY (id);

alter table public.products add constraint products_pkey PRIMARY KEY (id);

alter table public.treatments add constraint treatments_pkey PRIMARY KEY (id);

alter table public.pricing add constraint pricing_year_chk CHECK (((pricing_year >= 2000) AND (pricing_year <= 2100)));

alter table public.pricing add constraint pricing_retail_price_chk CHECK ((retail_price >= (0)::numeric));

alter table public.pricing add constraint pricing_pkey PRIMARY KEY (id);

alter table public.orders add constraint orders_brand_grower_pct_chk CHECK (((brand_grower_pct >= (0)::numeric) AND (brand_grower_pct <= (100)::numeric)));

alter table public.orders add constraint orders_total_units_chk CHECK ((total_units >= 0));

alter table public.orders add constraint orders_pkey PRIMARY KEY (id);

alter table public.order_items add constraint order_items_package_type_chk CHECK ((package_type = ANY (ARRAY['bag'::text, 'tote'::text])));

alter table public.order_items add constraint order_items_units_chk CHECK ((units > 0));

alter table public.order_items add constraint order_items_retail_price_chk CHECK ((retail_price_per_unit >= (0)::numeric));

alter table public.order_items add constraint order_items_tote_discount_chk CHECK ((tote_bulk_discount_per_unit >= (0)::numeric));

alter table public.order_items add constraint order_items_break_even_chk CHECK ((break_even_price_per_unit >= (0)::numeric));

alter table public.order_items add constraint order_items_pkey PRIMARY KEY (id);

alter table public.pricing add constraint pricing_season_year_chk CHECK (((season_year >= 2000) AND (season_year <= 2100)));

alter table public.deliveries add constraint deliveries_units_chk CHECK ((units_delivered > 0));

alter table public.deliveries add constraint deliveries_season_year_chk CHECK (((season_year >= 2000) AND (season_year <= 2100)));

alter table public.deliveries add constraint deliveries_pkey PRIMARY KEY (id);

alter table public.returns add constraint returns_units_chk CHECK ((units_returned > 0));

alter table public.returns add constraint returns_season_year_chk CHECK (((season_year >= 2000) AND (season_year <= 2100)));

alter table public.returns add constraint returns_pkey PRIMARY KEY (id);

alter table public.replants add constraint replants_units_chk CHECK ((units_replanted > 0));

alter table public.replants add constraint replants_season_year_chk CHECK (((season_year >= 2000) AND (season_year <= 2100)));

alter table public.replants add constraint replants_pkey PRIMARY KEY (id);

alter table public.invoice_adjustment_checks add constraint invoice_adjustment_checks_early_pay_bucket_check CHECK ((early_pay_bucket = ANY (ARRAY['EARLY_PAY'::text, 'NO_EARLY_PAY'::text, 'UNKNOWN'::text])));

alter table public.invoice_adjustment_checks add constraint invoice_adjustment_checks_pkey PRIMARY KEY (season_year, customer_id, product_id, treatment_id, early_pay_bucket);

alter table public.bayer_shipments add constraint bayer_shipments_shipment_number_chk CHECK ((length(TRIM(BOTH FROM shipment_number)) > 0));

alter table public.bayer_shipments add constraint bayer_shipments_pkey PRIMARY KEY (id);

alter table public.bayer_shipment_items add constraint bayer_shipment_items_pkey PRIMARY KEY (id);

alter table public.bayer_shipment_items add constraint bayer_shipment_items_units_chk CHECK ((units_received <> 0));

alter table public.bayer_shipments add constraint bayer_shipments_season_year_chk CHECK (((season_year >= 2000) AND (season_year <= 2100)));

alter table public.orders add constraint orders_early_pay_pct_nonneg_chk CHECK ((early_pay_pct >= (0)::numeric));

alter table public.products add constraint products_crop_chk CHECK ((crop = ANY (ARRAY['corn'::text, 'soybean'::text, 'packaging'::text])));

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_season_year_chk CHECK (((season_year >= 2000) AND (season_year <= 2100)));

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_pkey PRIMARY KEY (id);

alter table public.bayer_shipment_items add constraint bayer_shipment_items_package_type_chk CHECK ((lower(package_type) = ANY (ARRAY['bag'::text, 'tote'::text])));

alter table public.deliveries add constraint deliveries_package_type_chk CHECK ((lower(package_type) = ANY (ARRAY['bag'::text, 'tote'::text])));

alter table public.returns add constraint returns_package_type_chk CHECK ((lower(package_type) = ANY (ARRAY['bag'::text, 'tote'::text])));

alter table public.replants add constraint replants_package_type_chk CHECK ((lower(package_type) = ANY (ARRAY['bag'::text, 'tote'::text])));

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_unique UNIQUE NULLS NOT DISTINCT (user_id, season_year, product_id, treatment_id, seed_size, package_type);

alter table public.agent_threads add constraint agent_threads_pkey PRIMARY KEY (id);

alter table public.agent_messages add constraint agent_messages_role_check CHECK ((role = ANY (ARRAY['user'::text, 'assistant'::text, 'system'::text, 'tool'::text])));

alter table public.agent_messages add constraint agent_messages_pkey PRIMARY KEY (id);

alter table public.agent_tool_calls add constraint agent_tool_calls_pkey PRIMARY KEY (id);

alter table public.staged_deliveries add constraint staged_deliveries_status_check CHECK ((status = ANY (ARRAY['in_progress'::text, 'converted'::text, 'cancelled'::text])));

alter table public.staged_deliveries add constraint staged_deliveries_pkey PRIMARY KEY (id);

alter table public.staged_delivery_items add constraint staged_delivery_items_package_type_check CHECK ((package_type = ANY (ARRAY['bag'::text, 'tote'::text])));

alter table public.staged_delivery_items add constraint staged_delivery_items_units_staged_check CHECK ((units_staged > 0));

alter table public.staged_delivery_items add constraint staged_delivery_items_pkey PRIMARY KEY (id);

alter table public.delivery_headers add constraint delivery_headers_pkey PRIMARY KEY (id);

alter table public.pricing add constraint pricing_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.pricing add constraint pricing_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.orders add constraint orders_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT;

alter table public.returns add constraint returns_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.order_items add constraint order_items_order_id_fkey FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE;

alter table public.order_items add constraint order_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.order_items add constraint order_items_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.deliveries add constraint deliveries_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT;

alter table public.deliveries add constraint deliveries_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.deliveries add constraint deliveries_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.deliveries add constraint deliveries_order_id_fkey FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE SET NULL;

alter table public.deliveries add constraint deliveries_order_item_id_fkey FOREIGN KEY (order_item_id) REFERENCES order_items(id) ON DELETE SET NULL;

alter table public.returns add constraint returns_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT;

alter table public.returns add constraint returns_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.returns add constraint returns_order_id_fkey FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE SET NULL;

alter table public.returns add constraint returns_order_item_id_fkey FOREIGN KEY (order_item_id) REFERENCES order_items(id) ON DELETE SET NULL;

alter table public.replants add constraint replants_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT;

alter table public.replants add constraint replants_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.replants add constraint replants_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.replants add constraint replants_order_id_fkey FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE SET NULL;

alter table public.replants add constraint replants_order_item_id_fkey FOREIGN KEY (order_item_id) REFERENCES order_items(id) ON DELETE SET NULL;

alter table public.replants add constraint replants_original_delivery_id_fkey FOREIGN KEY (original_delivery_id) REFERENCES deliveries(id) ON DELETE SET NULL;

alter table public.replants add constraint replants_original_return_id_fkey FOREIGN KEY (original_return_id) REFERENCES returns(id) ON DELETE SET NULL;

alter table public.order_items add constraint order_items_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.bayer_shipment_items add constraint bayer_shipment_items_shipment_id_fkey FOREIGN KEY (shipment_id) REFERENCES bayer_shipments(id) ON DELETE CASCADE;

alter table public.bayer_shipment_items add constraint bayer_shipment_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.bayer_shipment_items add constraint bayer_shipment_items_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.customers add constraint customers_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.orders add constraint orders_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.deliveries add constraint deliveries_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.returns add constraint returns_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.replants add constraint replants_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.bayer_shipments add constraint bayer_shipments_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.bayer_shipment_items add constraint bayer_shipment_items_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.invoice_adjustment_checks add constraint invoice_adjustment_checks_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.bayer_shipment_items add constraint bayer_shipment_items_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES auth.users(id) ON DELETE SET NULL;

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES auth.users(id) ON DELETE SET NULL;

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.bayer_year_end_verifications add constraint bayer_year_end_verifications_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.deliveries add constraint deliveries_delivery_header_id_fkey FOREIGN KEY (delivery_header_id) REFERENCES delivery_headers(id) ON DELETE SET NULL;

alter table public.agent_threads add constraint agent_threads_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.agent_messages add constraint agent_messages_thread_id_fkey FOREIGN KEY (thread_id) REFERENCES agent_threads(id) ON DELETE CASCADE;

alter table public.agent_messages add constraint agent_messages_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.agent_tool_calls add constraint agent_tool_calls_thread_id_fkey FOREIGN KEY (thread_id) REFERENCES agent_threads(id) ON DELETE CASCADE;

alter table public.agent_tool_calls add constraint agent_tool_calls_message_id_fkey FOREIGN KEY (message_id) REFERENCES agent_messages(id) ON DELETE SET NULL;

alter table public.agent_tool_calls add constraint agent_tool_calls_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.staged_deliveries add constraint staged_deliveries_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.staged_deliveries add constraint staged_deliveries_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT;

alter table public.staged_delivery_items add constraint staged_delivery_items_staged_delivery_id_fkey FOREIGN KEY (staged_delivery_id) REFERENCES staged_deliveries(id) ON DELETE CASCADE;

alter table public.staged_delivery_items add constraint staged_delivery_items_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.staged_delivery_items add constraint staged_delivery_items_product_id_fkey FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT;

alter table public.staged_delivery_items add constraint staged_delivery_items_treatment_id_fkey FOREIGN KEY (treatment_id) REFERENCES treatments(id) ON DELETE RESTRICT;

alter table public.delivery_headers add constraint delivery_headers_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public.delivery_headers add constraint delivery_headers_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT;

CREATE UNIQUE INDEX customers_customer_name_uq ON public.customers USING btree (customer_name);

CREATE INDEX customers_user_id_idx ON public.customers USING btree (user_id);

CREATE INDEX order_items_order_idx ON public.order_items USING btree (order_id);

CREATE INDEX order_items_product_idx ON public.order_items USING btree (product_id);

CREATE INDEX order_items_treatment_idx ON public.order_items USING btree (treatment_id);

CREATE INDEX order_items_order_id_idx ON public.order_items USING btree (order_id);

CREATE INDEX order_items_user_id_idx ON public.order_items USING btree (user_id);

CREATE INDEX invoice_adjustment_checks_season_idx ON public.invoice_adjustment_checks USING btree (season_year, customer_id);

CREATE INDEX invoice_adjustment_checks_user_id_idx ON public.invoice_adjustment_checks USING btree (user_id);

CREATE UNIQUE INDEX treatments_treatment_name_uq ON public.treatments USING btree (treatment_name);

CREATE INDEX idx_pricing_season_year ON public.pricing USING btree (season_year);

CREATE INDEX idx_pricing_product ON public.pricing USING btree (product_id);

CREATE INDEX idx_pricing_treatment ON public.pricing USING btree (treatment_id);

CREATE INDEX pricing_product_year_idx ON public.pricing USING btree (product_id, pricing_year);

CREATE INDEX pricing_treatment_year_idx ON public.pricing USING btree (treatment_id, pricing_year);

CREATE UNIQUE INDEX pricing_product_treatment_season_uq ON public.pricing USING btree (product_id, treatment_id, season_year);

CREATE INDEX pricing_season_year_idx ON public.pricing USING btree (season_year);

CREATE INDEX pricing_product_season_idx ON public.pricing USING btree (product_id, season_year);

CREATE INDEX pricing_treatment_season_idx ON public.pricing USING btree (treatment_id, season_year);

CREATE UNIQUE INDEX products_product_name_uq ON public.products USING btree (product_name);

CREATE INDEX deliveries_user_season_product_treatment_seed_size_idx ON public.deliveries USING btree (user_id, season_year, product_id, treatment_id, seed_size);

CREATE INDEX deliveries_package_type_idx ON public.deliveries USING btree (package_type);

CREATE INDEX deliveries_customer_date_idx ON public.deliveries USING btree (customer_id, delivery_date DESC);

CREATE INDEX deliveries_season_customer_idx ON public.deliveries USING btree (season_year, customer_id);

CREATE INDEX deliveries_product_treatment_idx ON public.deliveries USING btree (product_id, treatment_id);

CREATE INDEX deliveries_order_item_idx ON public.deliveries USING btree (order_item_id);

CREATE INDEX deliveries_user_id_idx ON public.deliveries USING btree (user_id);

CREATE INDEX deliveries_delivery_header_id_idx ON public.deliveries USING btree (delivery_header_id) WHERE (delivery_header_id IS NOT NULL);

CREATE INDEX orders_customer_date_idx ON public.orders USING btree (customer_id, order_date DESC);

CREATE INDEX orders_season_year_date_idx ON public.orders USING btree (season_year, order_date DESC);

CREATE INDEX orders_season_year_idx ON public.orders USING btree (season_year);

CREATE INDEX orders_user_id_idx ON public.orders USING btree (user_id);

CREATE INDEX replants_user_season_product_treatment_seed_size_idx ON public.replants USING btree (user_id, season_year, product_id, treatment_id, seed_size);

CREATE INDEX replants_package_type_idx ON public.replants USING btree (package_type);

CREATE INDEX replants_customer_date_idx ON public.replants USING btree (customer_id, replant_date DESC);

CREATE INDEX replants_season_customer_idx ON public.replants USING btree (season_year, customer_id);

CREATE INDEX replants_product_treatment_idx ON public.replants USING btree (product_id, treatment_id);

CREATE INDEX replants_order_item_idx ON public.replants USING btree (order_item_id);

CREATE INDEX replants_original_delivery_idx ON public.replants USING btree (original_delivery_id);

CREATE INDEX replants_original_return_idx ON public.replants USING btree (original_return_id);

CREATE INDEX replants_user_id_idx ON public.replants USING btree (user_id);

CREATE INDEX bayer_shipments_date_idx ON public.bayer_shipments USING btree (shipment_date DESC);

CREATE INDEX bayer_shipments_user_id_idx ON public.bayer_shipments USING btree (user_id);

CREATE INDEX bayer_shipments_user_season_idx ON public.bayer_shipments USING btree (user_id, season_year, shipment_date DESC);

CREATE UNIQUE INDEX bayer_shipments_user_shipment_number_uq ON public.bayer_shipments USING btree (user_id, shipment_number);

CREATE INDEX bayer_shipment_items_user_product_treatment_seed_size_idx ON public.bayer_shipment_items USING btree (user_id, product_id, treatment_id, seed_size);

CREATE INDEX bayer_shipment_items_package_type_idx ON public.bayer_shipment_items USING btree (package_type);

CREATE INDEX bayer_shipment_items_product_treatment_idx ON public.bayer_shipment_items USING btree (product_id, treatment_id);

CREATE INDEX bayer_shipment_items_shipment_idx ON public.bayer_shipment_items USING btree (shipment_id);

CREATE INDEX bayer_shipment_items_user_id_idx ON public.bayer_shipment_items USING btree (user_id);

CREATE UNIQUE INDEX bayer_shipment_items_unique_line_v3 ON public.bayer_shipment_items USING btree (shipment_id, product_id, treatment_id, COALESCE(seed_size, ''::text), COALESCE(package_type, 'bag'::text));

CREATE INDEX returns_user_season_product_treatment_seed_size_idx ON public.returns USING btree (user_id, season_year, product_id, treatment_id, seed_size);

CREATE INDEX returns_package_type_idx ON public.returns USING btree (package_type);

CREATE INDEX returns_customer_date_idx ON public.returns USING btree (customer_id, return_date DESC);

CREATE INDEX returns_season_customer_idx ON public.returns USING btree (season_year, customer_id);

CREATE INDEX returns_product_treatment_idx ON public.returns USING btree (product_id, treatment_id);

CREATE INDEX returns_order_item_idx ON public.returns USING btree (order_item_id);

CREATE INDEX returns_user_id_idx ON public.returns USING btree (user_id);

CREATE INDEX idx_agent_threads_user_updated ON public.agent_threads USING btree (user_id, updated_at DESC);

CREATE INDEX idx_agent_tool_calls_thread_created ON public.agent_tool_calls USING btree (thread_id, created_at);

CREATE INDEX idx_agent_messages_thread_created ON public.agent_messages USING btree (thread_id, created_at);

CREATE INDEX delivery_headers_user_id_idx ON public.delivery_headers USING btree (user_id);

CREATE INDEX delivery_headers_customer_id_idx ON public.delivery_headers USING btree (customer_id);

CREATE INDEX delivery_headers_date_season_idx ON public.delivery_headers USING btree (delivery_date, season_year);

CREATE INDEX idx_staged_deliveries_user_status ON public.staged_deliveries USING btree (user_id, status);

CREATE INDEX idx_staged_deliveries_user_season ON public.staged_deliveries USING btree (user_id, season_year);

CREATE INDEX idx_staged_delivery_items_delivery ON public.staged_delivery_items USING btree (staged_delivery_id);

CREATE INDEX idx_staged_delivery_items_user_product ON public.staged_delivery_items USING btree (user_id, product_id, treatment_id);

CREATE INDEX bayer_year_end_verifications_user_season_idx ON public.bayer_year_end_verifications USING btree (user_id, season_year);

CREATE INDEX bayer_year_end_verifications_product_treatment_idx ON public.bayer_year_end_verifications USING btree (product_id, treatment_id);

alter table public.customers enable row level security;

alter table public.order_items enable row level security;

alter table public.invoice_adjustment_checks enable row level security;

alter table public.deliveries enable row level security;

alter table public.orders enable row level security;

alter table public.replants enable row level security;

alter table public.bayer_shipments enable row level security;

alter table public.bayer_shipment_items enable row level security;

alter table public.returns enable row level security;

alter table public.agent_threads enable row level security;

alter table public.agent_tool_calls enable row level security;

alter table public.agent_messages enable row level security;

alter table public.delivery_headers enable row level security;

alter table public.staged_deliveries enable row level security;

alter table public.staged_delivery_items enable row level security;

alter table public.bayer_year_end_verifications enable row level security;

create policy "year_end_verifications_select_own" on public.bayer_year_end_verifications as PERMISSIVE for SELECT to public using ((user_id = auth.uid()));

create policy "year_end_verifications_insert_own" on public.bayer_year_end_verifications as PERMISSIVE for INSERT to public with check ((user_id = auth.uid()));

create policy "year_end_verifications_update_own" on public.bayer_year_end_verifications as PERMISSIVE for UPDATE to public using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "Users can read own agent_threads" on public.agent_threads as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "Users can insert own agent_threads" on public.agent_threads as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "Users can update own agent_threads" on public.agent_threads as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid()));

create policy "Users can delete own agent_threads" on public.agent_threads as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "Users can read own agent_messages" on public.agent_messages as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "Users can insert own agent_messages" on public.agent_messages as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "Users can delete own agent_messages" on public.agent_messages as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "Users can read own agent_tool_calls" on public.agent_tool_calls as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "Users can insert own agent_tool_calls" on public.agent_tool_calls as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "Users can read own staged_deliveries" on public.staged_deliveries as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "Users can insert own staged_deliveries" on public.staged_deliveries as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "Users can update own staged_deliveries" on public.staged_deliveries as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid()));

create policy "Users can delete own staged_deliveries" on public.staged_deliveries as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "Users can read own staged_delivery_items" on public.staged_delivery_items as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "Users can insert own staged_delivery_items" on public.staged_delivery_items as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "Users can update own staged_delivery_items" on public.staged_delivery_items as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid()));

create policy "Users can delete own staged_delivery_items" on public.staged_delivery_items as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "Users can read own delivery_headers" on public.delivery_headers as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "Users can insert own delivery_headers" on public.delivery_headers as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "Users can update own delivery_headers" on public.delivery_headers as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid()));

create policy "Users can delete own delivery_headers" on public.delivery_headers as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "customers_select_own" on public.customers as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "customers_insert_own" on public.customers as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "customers_update_own" on public.customers as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "customers_delete_own" on public.customers as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "orders_select_own" on public.orders as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "orders_insert_own" on public.orders as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "orders_update_own" on public.orders as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "orders_delete_own" on public.orders as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "order_items_select_own" on public.order_items as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "order_items_insert_own" on public.order_items as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "order_items_update_own" on public.order_items as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "order_items_delete_own" on public.order_items as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "deliveries_select_own" on public.deliveries as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "deliveries_insert_own" on public.deliveries as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "deliveries_update_own" on public.deliveries as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "deliveries_delete_own" on public.deliveries as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "returns_select_own" on public.returns as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "returns_insert_own" on public.returns as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "returns_update_own" on public.returns as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "returns_delete_own" on public.returns as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "replants_select_own" on public.replants as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "replants_insert_own" on public.replants as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "replants_update_own" on public.replants as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "replants_delete_own" on public.replants as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "bayer_shipments_select_own" on public.bayer_shipments as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "bayer_shipments_insert_own" on public.bayer_shipments as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "bayer_shipments_update_own" on public.bayer_shipments as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "bayer_shipments_delete_own" on public.bayer_shipments as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "bayer_shipment_items_select_own" on public.bayer_shipment_items as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "bayer_shipment_items_insert_own" on public.bayer_shipment_items as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "bayer_shipment_items_update_own" on public.bayer_shipment_items as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "bayer_shipment_items_delete_own" on public.bayer_shipment_items as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

create policy "invoice_adjustment_checks_select_own" on public.invoice_adjustment_checks as PERMISSIVE for SELECT to authenticated using ((user_id = auth.uid()));

create policy "invoice_adjustment_checks_insert_own" on public.invoice_adjustment_checks as PERMISSIVE for INSERT to authenticated with check ((user_id = auth.uid()));

create policy "invoice_adjustment_checks_update_own" on public.invoice_adjustment_checks as PERMISSIVE for UPDATE to authenticated using ((user_id = auth.uid())) with check ((user_id = auth.uid()));

create policy "invoice_adjustment_checks_delete_own" on public.invoice_adjustment_checks as PERMISSIVE for DELETE to authenticated using ((user_id = auth.uid()));

CREATE TRIGGER trg_orders_updated_at BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_deliveries_updated_at BEFORE UPDATE ON public.deliveries FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_returns_updated_at BEFORE UPDATE ON public.returns FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_replants_updated_at BEFORE UPDATE ON public.replants FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_invoice_adjustment_checks_updated_at BEFORE UPDATE ON public.invoice_adjustment_checks FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_bayer_shipments_updated_at BEFORE UPDATE ON public.bayer_shipments FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_bayer_shipment_items_updated_at BEFORE UPDATE ON public.bayer_shipment_items FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_customers_set_user_id BEFORE INSERT ON public.customers FOR EACH ROW EXECUTE FUNCTION set_user_id_from_auth();

CREATE TRIGGER trg_orders_set_user_id BEFORE INSERT ON public.orders FOR EACH ROW EXECUTE FUNCTION set_user_id_from_auth();

CREATE TRIGGER trg_order_items_set_user_id BEFORE INSERT ON public.order_items FOR EACH ROW EXECUTE FUNCTION set_order_item_user_id();

CREATE TRIGGER trg_deliveries_set_user_id BEFORE INSERT ON public.deliveries FOR EACH ROW EXECUTE FUNCTION set_child_user_id();

CREATE TRIGGER trg_returns_set_user_id BEFORE INSERT ON public.returns FOR EACH ROW EXECUTE FUNCTION set_child_user_id();

CREATE TRIGGER trg_replants_set_user_id BEFORE INSERT ON public.replants FOR EACH ROW EXECUTE FUNCTION set_child_user_id();

CREATE TRIGGER trg_bayer_shipments_set_user_id BEFORE INSERT ON public.bayer_shipments FOR EACH ROW EXECUTE FUNCTION set_user_id_from_auth();

CREATE TRIGGER trg_bayer_shipment_items_set_user_id BEFORE INSERT ON public.bayer_shipment_items FOR EACH ROW EXECUTE FUNCTION set_bayer_shipment_item_user_id();

CREATE TRIGGER trg_bayer_shipment_items_verified_meta BEFORE UPDATE OF is_verified ON public.bayer_shipment_items FOR EACH ROW EXECUTE FUNCTION set_bayer_shipment_item_verified_meta();

CREATE TRIGGER trg_invoice_adjustment_checks_set_user_id BEFORE INSERT ON public.invoice_adjustment_checks FOR EACH ROW EXECUTE FUNCTION set_user_id_from_auth();

CREATE TRIGGER trg_bayer_year_end_verifications_updated_at BEFORE UPDATE ON public.bayer_year_end_verifications FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_bayer_year_end_verifications_verified_meta BEFORE UPDATE OF is_verified ON public.bayer_year_end_verifications FOR EACH ROW EXECUTE FUNCTION set_year_end_verification_meta();

CREATE TRIGGER trg_customers_updated_at BEFORE UPDATE ON public.customers FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_products_updated_at BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_treatments_updated_at BEFORE UPDATE ON public.treatments FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_pricing_updated_at BEFORE UPDATE ON public.pricing FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_agent_threads_updated_at BEFORE UPDATE ON public.agent_threads FOR EACH ROW EXECUTE FUNCTION set_agent_threads_updated_at();

CREATE TRIGGER trg_staged_deliveries_updated_at BEFORE UPDATE ON public.staged_deliveries FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_staged_delivery_items_updated_at BEFORE UPDATE ON public.staged_delivery_items FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_order_items_seed_size_corn BEFORE INSERT OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION validate_required_seed_size_for_corn();

CREATE TRIGGER trg_deliveries_seed_size_corn BEFORE INSERT OR UPDATE ON public.deliveries FOR EACH ROW EXECUTE FUNCTION validate_required_seed_size_for_corn();

CREATE TRIGGER trg_returns_seed_size_corn BEFORE INSERT OR UPDATE ON public.returns FOR EACH ROW EXECUTE FUNCTION validate_required_seed_size_for_corn();

CREATE TRIGGER trg_replants_seed_size_corn BEFORE INSERT OR UPDATE ON public.replants FOR EACH ROW EXECUTE FUNCTION validate_required_seed_size_for_corn();

CREATE TRIGGER trg_bayer_shipment_items_seed_size_corn BEFORE INSERT OR UPDATE ON public.bayer_shipment_items FOR EACH ROW EXECUTE FUNCTION validate_required_seed_size_for_corn();

CREATE TRIGGER trg_staged_delivery_items_seed_size_corn BEFORE INSERT OR UPDATE ON public.staged_delivery_items FOR EACH ROW EXECUTE FUNCTION validate_required_seed_size_for_corn();

create view public.v_pricing_break_even_wide as
 SELECT pc.season_year,
    pr.product_name AS product,
    pr.crop,
    pr.chu,
    pr.seed_trait,
    max(
        CASE
            WHEN tr.treatment_name = 'PONCHO'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "PONCHO",
    max(
        CASE
            WHEN tr.treatment_name = 'FUNGICIDE'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "FUNGICIDE",
    max(
        CASE
            WHEN tr.treatment_name = 'FUNGICIDE OPTIMIZE'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "FUNGICIDE OPTIMIZE",
    max(
        CASE
            WHEN tr.treatment_name = 'Fung/Insect'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "Fung/Insect",
    max(
        CASE
            WHEN tr.treatment_name = 'DIAMIDE'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "DIAMIDE",
    max(
        CASE
            WHEN tr.treatment_name = 'Poncho/i-374'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "Poncho/i-374",
    max(
        CASE
            WHEN tr.treatment_name = 'Fung/Insect/Opt'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "Fung/Insect/Opt",
    max(
        CASE
            WHEN tr.treatment_name = 'Fung/Insect/Ilevo'::text THEN
            CASE
                WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
                WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
                ELSE NULL::numeric
            END
            ELSE NULL::numeric
        END) AS "Fung/Insect/Ilevo"
   FROM pricing pc
     JOIN products pr ON pr.id = pc.product_id
     JOIN treatments tr ON tr.id = pc.treatment_id
  GROUP BY pc.season_year, pr.product_name, pr.crop, pr.chu, pr.seed_trait;

create view public.v_delivery_customer_order_status as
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
    oi.seed_size,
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

create view public.v_pricing_sheet_wide as
 SELECT pc.season_year,
    pr.product_name AS product,
    pr.crop,
    pr.chu,
    pr.seed_trait,
    max(
        CASE
            WHEN tr.treatment_name = 'PONCHO'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "PONCHO",
    max(
        CASE
            WHEN tr.treatment_name = 'FUNGICIDE'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "FUNGICIDE",
    max(
        CASE
            WHEN tr.treatment_name = 'FUNGICIDE OPTIMIZE'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "FUNGICIDE OPTIMIZE",
    max(
        CASE
            WHEN tr.treatment_name = 'Fung/Insect'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "Fung/Insect",
    max(
        CASE
            WHEN tr.treatment_name = 'DIAMIDE'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "DIAMIDE",
    max(
        CASE
            WHEN tr.treatment_name = 'Poncho/i-374'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "Poncho/i-374",
    max(
        CASE
            WHEN tr.treatment_name = 'Fung/Insect/Opt'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "Fung/Insect/Opt",
    max(
        CASE
            WHEN tr.treatment_name = 'Fung/Insect/Ilevo'::text THEN pc.retail_price
            ELSE NULL::numeric
        END) AS "Fung/Insect/Ilevo"
   FROM pricing pc
     JOIN products pr ON pr.id = pc.product_id
     JOIN treatments tr ON tr.id = pc.treatment_id
  GROUP BY pc.season_year, pr.product_name, pr.crop, pr.chu, pr.seed_trait;

create view public.v_pricing_sheet as
 SELECT pc.pricing_year,
    pr.product_name,
    pr.crop,
    pr.chu,
    pr.seed_trait,
    tr.treatment_name,
    pc.retail_price,
        CASE
            WHEN pr.crop = 'corn'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 56.65, 2)
            WHEN pr.crop = 'soybean'::text THEN round(pc.retail_price - 0.075 * pc.retail_price - 10.40, 2)
            ELSE NULL::numeric
        END AS break_even_price
   FROM pricing pc
     JOIN products pr ON pr.id = pc.product_id
     JOIN treatments tr ON tr.id = pc.treatment_id;

create view public.v_bayer_shipments_headers as
 SELECT id AS shipment_id,
    shipment_date,
    season_year,
    shipment_number,
    created_at,
    updated_at
   FROM bayer_shipments s
  WHERE user_id = auth.uid();

create view public.v_pricing_options as
 SELECT pr.season_year,
    p.id AS product_id,
    p.product_name,
    p.crop,
    p.chu,
    p.seed_trait,
    t.id AS treatment_id,
    t.treatment_name,
    pr.retail_price,
        CASE
            WHEN lower(p.crop) = 'corn'::text THEN pr.retail_price - 0.075 * pr.retail_price - 56.65
            WHEN lower(p.crop) = 'soybean'::text THEN pr.retail_price - 0.075 * pr.retail_price - 10.40
            ELSE NULL::numeric
        END AS break_even_price
   FROM pricing pr
     JOIN products p ON p.id = pr.product_id
     JOIN treatments t ON t.id = pr.treatment_id;

create view public.v_bayer_shipments as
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
    i.seed_size,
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

create view public.v_current_season as
 SELECT max(season_year) AS season_year
   FROM pricing;

create view public.v_bayer_year_end_totals as
 SELECT s.season_year,
    i.product_id,
    p.product_name,
    i.treatment_id,
    t.treatment_name,
    i.seed_size,
    i.package_type,
    sum(i.units_received)::integer AS net_units,
    COALESCE(v.is_verified, false) AS is_verified,
    v.verified_at,
    v.verified_by
   FROM bayer_shipments s
     JOIN bayer_shipment_items i ON i.shipment_id = s.id
     JOIN products p ON p.id = i.product_id
     JOIN treatments t ON t.id = i.treatment_id
     LEFT JOIN bayer_year_end_verifications v ON v.user_id = s.user_id AND v.season_year = s.season_year AND v.product_id = i.product_id AND v.treatment_id = i.treatment_id AND NOT v.seed_size IS DISTINCT FROM i.seed_size AND NOT v.package_type IS DISTINCT FROM i.package_type
  WHERE s.user_id = auth.uid()
  GROUP BY s.season_year, i.product_id, p.product_name, i.treatment_id, t.treatment_name, i.seed_size, i.package_type, v.is_verified, v.verified_at, v.verified_by;

create view public.v_pricing_seasons as
 SELECT DISTINCT season_year
   FROM pricing
  ORDER BY season_year DESC;

create view public.v_returns_this_season as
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
    r.seed_size,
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

create view public.v_replants_this_season as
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
    rp.seed_size,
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

create view public.v_agent_customer_deliveries as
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
    d.seed_size,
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

create view public.v_agent_customer_returns as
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
    r.seed_size,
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

create view public.v_agent_customer_replants as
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
    rp.seed_size,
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

create view public.v_orders_this_season with (security_invoker=true) as
 SELECT o.id,
    o.order_date,
    o.customer_id,
    o.brand_grower_pct,
    o.early_pay_pct,
    o.subtotal_before_discounts,
    o.brand_grower_discount_total,
    o.tote_bulk_discount_total,
    o.subtotal_after_discounts_before_early_pay,
    o.early_pay_discount_total,
    o.total_after_all_discounts,
    o.total_profit,
    o.avg_profit_per_unit,
    o.total_units,
    o.created_at,
    o.updated_at,
    o.season_year,
    o.user_id,
    c.customer_name,
    c.farm_name,
    c.phone_number
   FROM orders o
     JOIN customers c ON c.id = o.customer_id
  WHERE o.user_id = auth.uid() AND c.user_id = auth.uid() AND o.season_year = (( SELECT max(pr.season_year) AS max
           FROM pricing pr));

create view public.v_dashboard_kpis_by_season with (security_invoker=true) as
 SELECT o.season_year,
    COALESCE(sum(oi.units), 0::bigint)::integer AS total_units_sold,
    COALESCE(sum(oi.line_total_after_all_discounts), 0::numeric) AS total_sales,
    COALESCE(sum(oi.total_profit), 0::numeric) AS total_profit,
    COALESCE(sum(COALESCE(oi.brand_grower_discount_amount, 0::numeric) + COALESCE(oi.tote_bulk_discount_amount, 0::numeric) + COALESCE(oi.early_pay_discount_amount, 0::numeric)), 0::numeric) AS total_discounts_given,
        CASE
            WHEN COALESCE(sum(oi.units), 0::bigint) = 0 THEN 0::numeric
            ELSE round(sum(oi.line_total_after_all_discounts) / NULLIF(sum(oi.units), 0)::numeric, 2)
        END AS avg_price_per_unit,
        CASE
            WHEN COALESCE(sum(oi.units), 0::bigint) = 0 THEN 0::numeric
            ELSE round(sum(oi.total_profit) / NULLIF(sum(oi.units), 0)::numeric, 2)
        END AS avg_profit_per_unit
   FROM orders o
     JOIN order_items oi ON oi.order_id = o.id
  WHERE o.user_id = auth.uid() AND oi.user_id = auth.uid()
  GROUP BY o.season_year;

create view public.v_dashboard_kpis_by_season_crop with (security_invoker=true) as
 SELECT o.season_year,
    p.crop,
    COALESCE(sum(oi.units), 0::bigint)::integer AS total_units_sold,
    COALESCE(sum(oi.line_total_after_all_discounts), 0::numeric) AS total_sales,
    COALESCE(sum(oi.total_profit), 0::numeric) AS total_profit,
    COALESCE(sum(COALESCE(oi.brand_grower_discount_amount, 0::numeric) + COALESCE(oi.tote_bulk_discount_amount, 0::numeric) + COALESCE(oi.early_pay_discount_amount, 0::numeric)), 0::numeric) AS total_discounts_given,
        CASE
            WHEN COALESCE(sum(oi.units), 0::bigint) = 0 THEN 0::numeric
            ELSE round(sum(oi.line_total_after_all_discounts) / NULLIF(sum(oi.units), 0)::numeric, 2)
        END AS avg_price_per_unit,
        CASE
            WHEN COALESCE(sum(oi.units), 0::bigint) = 0 THEN 0::numeric
            ELSE round(sum(oi.total_profit) / NULLIF(sum(oi.units), 0)::numeric, 2)
        END AS avg_profit_per_unit
   FROM orders o
     JOIN order_items oi ON oi.order_id = o.id
     JOIN products p ON p.id = oi.product_id
  WHERE o.user_id = auth.uid() AND oi.user_id = auth.uid()
  GROUP BY o.season_year, p.crop;

create view public.v_staged_deliveries as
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
    sdi.seed_size,
    sdi.package_type,
    sdi.units_staged
   FROM staged_deliveries sd
     JOIN customers c ON c.id = sd.customer_id AND c.user_id = sd.user_id
     JOIN staged_delivery_items sdi ON sdi.staged_delivery_id = sd.id AND sdi.user_id = sd.user_id
     JOIN products p ON p.id = sdi.product_id
     JOIN treatments t ON t.id = sdi.treatment_id
  WHERE sd.user_id = auth.uid();

create view public.v_staged_inventory_by_item as
 SELECT sd.user_id,
    sd.season_year,
    sdi.product_id,
    p.product_name,
    sdi.treatment_id,
    t.treatment_name,
    sdi.seed_size,
    sdi.package_type,
    sum(sdi.units_staged)::integer AS units_staged
   FROM staged_delivery_items sdi
     JOIN staged_deliveries sd ON sd.id = sdi.staged_delivery_id
     JOIN products p ON p.id = sdi.product_id
     JOIN treatments t ON t.id = sdi.treatment_id
  WHERE sd.user_id = auth.uid() AND sd.status = 'in_progress'::text
  GROUP BY sd.user_id, sd.season_year, sdi.product_id, p.product_name, sdi.treatment_id, t.treatment_name, sdi.seed_size, sdi.package_type;

create view public.v_dashboard_crop_summary_by_season with (security_invoker=true) as
 SELECT o.season_year,
    p.crop,
    COALESCE(sum(oi.units), 0::bigint)::integer AS total_units,
    COALESCE(sum(oi.line_total_after_all_discounts), 0::numeric) AS total_sales,
    COALESCE(sum(oi.total_profit), 0::numeric) AS total_profit
   FROM orders o
     JOIN order_items oi ON oi.order_id = o.id
     JOIN products p ON p.id = oi.product_id
  WHERE o.user_id = auth.uid() AND oi.user_id = auth.uid()
  GROUP BY o.season_year, p.crop;

create view public.v_dashboard_treatment_mix_by_season_crop with (security_invoker=true) as
 SELECT o.season_year,
    p.crop,
    t.treatment_name,
    COALESCE(sum(oi.units), 0::bigint)::integer AS total_units,
    COALESCE(sum(oi.line_total_after_all_discounts), 0::numeric) AS total_sales,
    COALESCE(sum(oi.total_profit), 0::numeric) AS total_profit
   FROM orders o
     JOIN order_items oi ON oi.order_id = o.id
     JOIN products p ON p.id = oi.product_id
     JOIN treatments t ON t.id = oi.treatment_id
  WHERE o.user_id = auth.uid() AND oi.user_id = auth.uid()
  GROUP BY o.season_year, p.crop, t.treatment_name;

create view public.v_dashboard_customer_volume_buckets_by_season_crop with (security_invoker=true) as
 WITH customer_crop_totals AS (
         SELECT o.season_year,
            o.customer_id,
            p.crop,
            sum(oi.units)::integer AS total_units,
            COALESCE(sum(oi.line_total_after_all_discounts), 0::numeric) AS total_sales,
            COALESCE(sum(oi.total_profit), 0::numeric) AS total_profit
           FROM orders o
             JOIN order_items oi ON oi.order_id = o.id
             JOIN products p ON p.id = oi.product_id
          WHERE o.user_id = auth.uid() AND oi.user_id = auth.uid() AND (p.crop = ANY (ARRAY['corn'::text, 'soybean'::text]))
          GROUP BY o.season_year, o.customer_id, p.crop
        ), bucketed AS (
         SELECT customer_crop_totals.season_year,
            customer_crop_totals.crop,
            customer_crop_totals.customer_id,
            customer_crop_totals.total_units,
            customer_crop_totals.total_sales,
            customer_crop_totals.total_profit,
                CASE
                    WHEN customer_crop_totals.total_units < 50 THEN '01: <50'::text
                    WHEN customer_crop_totals.total_units < 100 THEN '02: 50-99'::text
                    WHEN customer_crop_totals.total_units < 250 THEN '03: 100-249'::text
                    WHEN customer_crop_totals.total_units < 500 THEN '04: 250-499'::text
                    WHEN customer_crop_totals.total_units < 1000 THEN '05: 500-999'::text
                    ELSE '06: 1000+'::text
                END AS volume_bucket
           FROM customer_crop_totals
        )
 SELECT season_year,
    crop,
    volume_bucket,
    count(DISTINCT customer_id)::integer AS customer_count,
    sum(total_units)::integer AS bucket_total_units,
    COALESCE(sum(total_sales), 0::numeric) AS bucket_total_sales,
        CASE
            WHEN COALESCE(sum(total_units), 0::bigint) = 0 THEN 0::numeric
            ELSE round(sum(total_sales) / NULLIF(sum(total_units), 0)::numeric, 2)
        END AS avg_price_per_unit,
    COALESCE(sum(total_profit), 0::numeric) AS bucket_total_profit
   FROM bucketed
  GROUP BY season_year, crop, volume_bucket
  ORDER BY season_year DESC, crop, volume_bucket;

create view public.v_agent_customer_current_season_orders as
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
    oi.seed_size,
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

create view public.v_order_items_this_season as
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
    oi.seed_size,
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

create view public.v_customer_adjustment_report_deliveries as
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
    d.seed_size,
    d.package_type,
    d.units_delivered,
    d.notes
   FROM deliveries d
     JOIN customers c ON c.id = d.customer_id
     JOIN products p ON p.id = d.product_id
     JOIN treatments t ON t.id = d.treatment_id
  WHERE d.user_id = auth.uid();

create view public.v_customer_adjustment_report_orders as
 SELECT o.user_id,
    o.season_year,
    o.customer_id,
    c.customer_name,
    c.farm_name,
    o.id AS order_id,
    o.order_date,
    oi.product_id,
    p.product_name,
    oi.treatment_id,
    t.treatment_name,
    oi.seed_size,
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

create view public.v_customer_adjustment_report_replants as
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
    rp.seed_size,
    rp.package_type,
    rp.units_replanted,
    rp.notes
   FROM replants rp
     JOIN customers c ON c.id = rp.customer_id
     JOIN products p ON p.id = rp.product_id
     JOIN treatments t ON t.id = rp.treatment_id
  WHERE rp.user_id = auth.uid();

create view public.v_year_end_adjustments as
 WITH ordered AS (
         SELECT o_1.season_year,
            o_1.customer_id,
            oi.product_id,
            oi.treatment_id,
                CASE
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END AS early_pay_bucket,
            sum(oi.units)::integer AS units_ordered,
            max(COALESCE(o_1.early_pay_pct, 0::numeric))::integer AS early_pay_pct
           FROM orders o_1
             JOIN order_items oi ON oi.order_id = o_1.id
          WHERE o_1.user_id = auth.uid()
          GROUP BY o_1.season_year, o_1.customer_id, oi.product_id, oi.treatment_id, (
                CASE
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), delivered AS (
         SELECT d_1.season_year,
            d_1.customer_id,
            d_1.product_id,
            d_1.treatment_id,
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
          GROUP BY d_1.season_year, d_1.customer_id, d_1.product_id, d_1.treatment_id, (
                CASE
                    WHEN d_1.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), replanted AS (
         SELECT rp.season_year,
            rp.customer_id,
            rp.product_id,
            rp.treatment_id,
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
          GROUP BY rp.season_year, rp.customer_id, rp.product_id, rp.treatment_id, (
                CASE
                    WHEN rp.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), returned AS (
         SELECT r_1.season_year,
            r_1.customer_id,
            r_1.product_id,
            r_1.treatment_id,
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
          GROUP BY r_1.season_year, r_1.customer_id, r_1.product_id, r_1.treatment_id, (
                CASE
                    WHEN r_1.order_item_id IS NULL THEN 'UNKNOWN'::text
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END)
        ), keys AS (
         SELECT ordered.season_year,
            ordered.customer_id,
            ordered.product_id,
            ordered.treatment_id,
            ordered.early_pay_bucket
           FROM ordered
        UNION
         SELECT delivered.season_year,
            delivered.customer_id,
            delivered.product_id,
            delivered.treatment_id,
            delivered.early_pay_bucket
           FROM delivered
        UNION
         SELECT replanted.season_year,
            replanted.customer_id,
            replanted.product_id,
            replanted.treatment_id,
            replanted.early_pay_bucket
           FROM replanted
        UNION
         SELECT returned.season_year,
            returned.customer_id,
            returned.product_id,
            returned.treatment_id,
            returned.early_pay_bucket
           FROM returned
        )
 SELECT k.season_year,
    k.customer_id,
    c.customer_name,
    k.product_id,
    p.product_name,
    k.treatment_id,
    t.treatment_name,
    k.early_pay_bucket,
    o.early_pay_pct,
    COALESCE(o.units_ordered, 0) AS units_ordered,
    COALESCE(d.units_delivered, 0) AS units_delivered,
    COALESCE(rep.units_replanted, 0) AS units_replanted,
    COALESCE(r.units_returned, 0) AS units_returned,
    COALESCE(o.units_ordered, 0) - COALESCE(d.units_delivered, 0) - COALESCE(rep.units_replanted, 0) + COALESCE(r.units_returned, 0) AS net_units,
    COALESCE(ch.is_completed, false) AS is_completed,
    ch.completed_at
   FROM keys k
     JOIN customers c ON c.id = k.customer_id
     JOIN products p ON p.id = k.product_id
     JOIN treatments t ON t.id = k.treatment_id
     LEFT JOIN ordered o ON o.season_year = k.season_year AND o.customer_id = k.customer_id AND o.product_id = k.product_id AND o.treatment_id = k.treatment_id AND o.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN delivered d ON d.season_year = k.season_year AND d.customer_id = k.customer_id AND d.product_id = k.product_id AND d.treatment_id = k.treatment_id AND d.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN replanted rep ON rep.season_year = k.season_year AND rep.customer_id = k.customer_id AND rep.product_id = k.product_id AND rep.treatment_id = k.treatment_id AND rep.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN returned r ON r.season_year = k.season_year AND r.customer_id = k.customer_id AND r.product_id = k.product_id AND r.treatment_id = k.treatment_id AND r.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN invoice_adjustment_checks ch ON ch.season_year = k.season_year AND ch.customer_id = k.customer_id AND ch.product_id = k.product_id AND ch.treatment_id = k.treatment_id AND ch.early_pay_bucket = k.early_pay_bucket AND ch.user_id = auth.uid()
  WHERE COALESCE(p.crop, ''::text) <> 'packaging'::text;

create view public.v_customer_adjustment_report_returns as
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
    r.seed_size,
    r.package_type,
    r.units_returned,
    r.notes
   FROM returns r
     JOIN customers c ON c.id = r.customer_id
     JOIN products p ON p.id = r.product_id
     JOIN treatments t ON t.id = r.treatment_id
  WHERE r.user_id = auth.uid();

create view public.v_customer_adjustment_report_summary as
 WITH ordered AS (
         SELECT o_1.user_id,
            o_1.season_year,
            o_1.customer_id,
            oi.product_id,
            oi.treatment_id,
            oi.seed_size,
            oi.package_type,
                CASE
                    WHEN COALESCE(oi.early_pay_discount_amount, 0::numeric) <> 0::numeric OR COALESCE(o_1.early_pay_pct, 0::numeric) <> 0::numeric THEN 'EARLY_PAY'::text
                    ELSE 'NO_EARLY_PAY'::text
                END AS early_pay_bucket,
            sum(oi.units)::integer AS units_ordered
           FROM orders o_1
             JOIN order_items oi ON oi.order_id = o_1.id
          WHERE o_1.user_id = auth.uid()
          GROUP BY o_1.user_id, o_1.season_year, o_1.customer_id, oi.product_id, oi.treatment_id, oi.seed_size, oi.package_type, (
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
            d_1.seed_size,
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
          GROUP BY d_1.user_id, d_1.season_year, d_1.customer_id, d_1.product_id, d_1.treatment_id, d_1.seed_size, d_1.package_type, (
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
            rp.seed_size,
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
          GROUP BY rp.user_id, rp.season_year, rp.customer_id, rp.product_id, rp.treatment_id, rp.seed_size, rp.package_type, (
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
            r_1.seed_size,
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
          GROUP BY r_1.user_id, r_1.season_year, r_1.customer_id, r_1.product_id, r_1.treatment_id, r_1.seed_size, r_1.package_type, (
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
            ordered.seed_size,
            ordered.package_type,
            ordered.early_pay_bucket
           FROM ordered
        UNION
         SELECT delivered.user_id,
            delivered.season_year,
            delivered.customer_id,
            delivered.product_id,
            delivered.treatment_id,
            delivered.seed_size,
            delivered.package_type,
            delivered.early_pay_bucket
           FROM delivered
        UNION
         SELECT replanted.user_id,
            replanted.season_year,
            replanted.customer_id,
            replanted.product_id,
            replanted.treatment_id,
            replanted.seed_size,
            replanted.package_type,
            replanted.early_pay_bucket
           FROM replanted
        UNION
         SELECT returned.user_id,
            returned.season_year,
            returned.customer_id,
            returned.product_id,
            returned.treatment_id,
            returned.seed_size,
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
    k.seed_size,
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
     LEFT JOIN ordered o ON o.user_id = k.user_id AND o.season_year = k.season_year AND o.customer_id = k.customer_id AND o.product_id = k.product_id AND o.treatment_id = k.treatment_id AND NOT o.seed_size IS DISTINCT FROM k.seed_size AND o.package_type = k.package_type AND o.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN delivered d ON d.user_id = k.user_id AND d.season_year = k.season_year AND d.customer_id = k.customer_id AND d.product_id = k.product_id AND d.treatment_id = k.treatment_id AND NOT d.seed_size IS DISTINCT FROM k.seed_size AND d.package_type = k.package_type AND d.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN replanted rep ON rep.user_id = k.user_id AND rep.season_year = k.season_year AND rep.customer_id = k.customer_id AND rep.product_id = k.product_id AND rep.treatment_id = k.treatment_id AND NOT rep.seed_size IS DISTINCT FROM k.seed_size AND rep.package_type = k.package_type AND rep.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN returned r ON r.user_id = k.user_id AND r.season_year = k.season_year AND r.customer_id = k.customer_id AND r.product_id = k.product_id AND r.treatment_id = k.treatment_id AND NOT r.seed_size IS DISTINCT FROM k.seed_size AND r.package_type = k.package_type AND r.early_pay_bucket = k.early_pay_bucket
     LEFT JOIN invoice_adjustment_checks ch ON ch.user_id = k.user_id AND ch.season_year = k.season_year AND ch.customer_id = k.customer_id AND ch.product_id = k.product_id AND ch.treatment_id = k.treatment_id AND ch.early_pay_bucket = k.early_pay_bucket
  WHERE COALESCE(p.crop, ''::text) <> 'packaging'::text;

create view public.v_customer_adjustment_report_packaging as
 WITH pkg_delivered AS (
         SELECT d_1.user_id,
            d_1.season_year,
            d_1.customer_id,
            d_1.product_id,
            sum(d_1.units_delivered)::integer AS units_delivered
           FROM deliveries d_1
             JOIN products p_1 ON p_1.id = d_1.product_id
          WHERE p_1.crop = 'packaging'::text AND d_1.user_id = auth.uid()
          GROUP BY d_1.user_id, d_1.season_year, d_1.customer_id, d_1.product_id
        ), pkg_returned AS (
         SELECT r_1.user_id,
            r_1.season_year,
            r_1.customer_id,
            r_1.product_id,
            sum(r_1.units_returned)::integer AS units_returned
           FROM returns r_1
             JOIN products p_1 ON p_1.id = r_1.product_id
          WHERE p_1.crop = 'packaging'::text AND r_1.user_id = auth.uid()
          GROUP BY r_1.user_id, r_1.season_year, r_1.customer_id, r_1.product_id
        ), pkg_keys AS (
         SELECT pkg_delivered.user_id,
            pkg_delivered.season_year,
            pkg_delivered.customer_id,
            pkg_delivered.product_id
           FROM pkg_delivered
        UNION
         SELECT pkg_returned.user_id,
            pkg_returned.season_year,
            pkg_returned.customer_id,
            pkg_returned.product_id
           FROM pkg_returned
        )
 SELECT k.user_id,
    k.season_year,
    k.customer_id,
    c.customer_name,
    c.farm_name,
    p.product_name AS packaging_item,
    COALESCE(d.units_delivered, 0) AS units_delivered,
    COALESCE(r.units_returned, 0) AS units_returned,
    COALESCE(d.units_delivered, 0) - COALESCE(r.units_returned, 0) AS net_outstanding
   FROM pkg_keys k
     JOIN customers c ON c.id = k.customer_id
     JOIN products p ON p.id = k.product_id
     LEFT JOIN pkg_delivered d ON d.user_id = k.user_id AND d.season_year = k.season_year AND d.customer_id = k.customer_id AND d.product_id = k.product_id
     LEFT JOIN pkg_returned r ON r.user_id = k.user_id AND r.season_year = k.season_year AND r.customer_id = k.customer_id AND r.product_id = k.product_id;

create view public.v_customer_adjustment_report_packaging_detail as
 SELECT d.user_id,
    d.season_year,
    d.customer_id,
    c.customer_name,
    c.farm_name,
    'delivery'::text AS movement_type,
    d.delivery_date AS movement_date,
    d.id AS movement_id,
    p.product_name AS packaging_item,
    d.units_delivered AS units,
    d.notes
   FROM deliveries d
     JOIN customers c ON c.id = d.customer_id
     JOIN products p ON p.id = d.product_id
  WHERE p.crop = 'packaging'::text AND d.user_id = auth.uid()
UNION ALL
 SELECT r.user_id,
    r.season_year,
    r.customer_id,
    c.customer_name,
    c.farm_name,
    'return'::text AS movement_type,
    r.return_date AS movement_date,
    r.id AS movement_id,
    p.product_name AS packaging_item,
    r.units_returned AS units,
    r.notes
   FROM returns r
     JOIN customers c ON c.id = r.customer_id
     JOIN products p ON p.id = r.product_id
  WHERE p.crop = 'packaging'::text AND r.user_id = auth.uid();

create view public.v_on_hand_inventory as
 WITH received AS (
         SELECT i.product_id,
            i.treatment_id,
            i.seed_size,
            i.package_type,
            sum(i.units_received)::integer AS units_received
           FROM bayer_shipment_items i
          WHERE i.user_id = auth.uid()
          GROUP BY i.product_id, i.treatment_id, i.seed_size, i.package_type
        ), delivered AS (
         SELECT d.product_id,
            d.treatment_id,
            d.seed_size,
            d.package_type,
            sum(d.units_delivered)::integer AS units_delivered
           FROM deliveries d
          WHERE d.user_id = auth.uid()
          GROUP BY d.product_id, d.treatment_id, d.seed_size, d.package_type
        ), replanted AS (
         SELECT rp.product_id,
            rp.treatment_id,
            rp.seed_size,
            rp.package_type,
            sum(rp.units_replanted)::integer AS units_replanted
           FROM replants rp
          WHERE rp.user_id = auth.uid()
          GROUP BY rp.product_id, rp.treatment_id, rp.seed_size, rp.package_type
        ), returned AS (
         SELECT r.product_id,
            r.treatment_id,
            r.seed_size,
            r.package_type,
            sum(r.units_returned)::integer AS units_returned
           FROM returns r
          WHERE r.user_id = auth.uid()
          GROUP BY r.product_id, r.treatment_id, r.seed_size, r.package_type
        ), staged AS (
         SELECT sdi.product_id,
            sdi.treatment_id,
            sdi.seed_size,
            sdi.package_type,
            sum(sdi.units_staged)::integer AS units_staged
           FROM staged_delivery_items sdi
             JOIN staged_deliveries sd ON sd.id = sdi.staged_delivery_id
          WHERE sd.user_id = auth.uid() AND sd.status = 'in_progress'::text
          GROUP BY sdi.product_id, sdi.treatment_id, sdi.seed_size, sdi.package_type
        ), keys AS (
         SELECT received.product_id,
            received.treatment_id,
            received.seed_size,
            received.package_type
           FROM received
        UNION
         SELECT delivered.product_id,
            delivered.treatment_id,
            delivered.seed_size,
            delivered.package_type
           FROM delivered
        UNION
         SELECT replanted.product_id,
            replanted.treatment_id,
            replanted.seed_size,
            replanted.package_type
           FROM replanted
        UNION
         SELECT returned.product_id,
            returned.treatment_id,
            returned.seed_size,
            returned.package_type
           FROM returned
        UNION
         SELECT staged.product_id,
            staged.treatment_id,
            staged.seed_size,
            staged.package_type
           FROM staged
        )
 SELECT k.product_id,
    p.product_name,
    k.treatment_id,
    t.treatment_name,
    k.seed_size,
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
     LEFT JOIN received rc ON rc.product_id = k.product_id AND rc.treatment_id = k.treatment_id AND NOT rc.seed_size IS DISTINCT FROM k.seed_size AND NOT rc.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN delivered dv ON dv.product_id = k.product_id AND dv.treatment_id = k.treatment_id AND NOT dv.seed_size IS DISTINCT FROM k.seed_size AND NOT dv.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN replanted rpl ON rpl.product_id = k.product_id AND rpl.treatment_id = k.treatment_id AND NOT rpl.seed_size IS DISTINCT FROM k.seed_size AND NOT rpl.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN returned rt ON rt.product_id = k.product_id AND rt.treatment_id = k.treatment_id AND NOT rt.seed_size IS DISTINCT FROM k.seed_size AND NOT rt.package_type IS DISTINCT FROM k.package_type
     LEFT JOIN staged sg ON sg.product_id = k.product_id AND sg.treatment_id = k.treatment_id AND NOT sg.seed_size IS DISTINCT FROM k.seed_size AND NOT sg.package_type IS DISTINCT FROM k.package_type;

create view public.v_crop_customer_movement_summary as
 WITH delivered AS (
         SELECT d_1.user_id,
            d_1.season_year,
                CASE lower(COALESCE(p.crop, ''::text))
                    WHEN 'corn'::text THEN 'corn'::text
                    WHEN 'soybean'::text THEN 'beans'::text
                    WHEN 'soybeans'::text THEN 'beans'::text
                    WHEN 'bean'::text THEN 'beans'::text
                    WHEN 'beans'::text THEN 'beans'::text
                    ELSE lower(COALESCE(p.crop, ''::text))
                END AS crop_group,
            d_1.customer_id,
            COALESCE(d_1.package_type, 'bag'::text) AS package_type,
            sum(d_1.units_delivered)::integer AS units_delivered
           FROM deliveries d_1
             JOIN products p ON p.id = d_1.product_id
          WHERE d_1.user_id = auth.uid() AND COALESCE(p.crop, ''::text) <> 'packaging'::text
          GROUP BY d_1.user_id, d_1.season_year, (
                CASE lower(COALESCE(p.crop, ''::text))
                    WHEN 'corn'::text THEN 'corn'::text
                    WHEN 'soybean'::text THEN 'beans'::text
                    WHEN 'soybeans'::text THEN 'beans'::text
                    WHEN 'bean'::text THEN 'beans'::text
                    WHEN 'beans'::text THEN 'beans'::text
                    ELSE lower(COALESCE(p.crop, ''::text))
                END), d_1.customer_id, (COALESCE(d_1.package_type, 'bag'::text))
        ), returned AS (
         SELECT r_1.user_id,
            r_1.season_year,
                CASE lower(COALESCE(p.crop, ''::text))
                    WHEN 'corn'::text THEN 'corn'::text
                    WHEN 'soybean'::text THEN 'beans'::text
                    WHEN 'soybeans'::text THEN 'beans'::text
                    WHEN 'bean'::text THEN 'beans'::text
                    WHEN 'beans'::text THEN 'beans'::text
                    ELSE lower(COALESCE(p.crop, ''::text))
                END AS crop_group,
            r_1.customer_id,
            COALESCE(r_1.package_type, 'bag'::text) AS package_type,
            sum(r_1.units_returned)::integer AS units_returned
           FROM returns r_1
             JOIN products p ON p.id = r_1.product_id
          WHERE r_1.user_id = auth.uid() AND COALESCE(p.crop, ''::text) <> 'packaging'::text
          GROUP BY r_1.user_id, r_1.season_year, (
                CASE lower(COALESCE(p.crop, ''::text))
                    WHEN 'corn'::text THEN 'corn'::text
                    WHEN 'soybean'::text THEN 'beans'::text
                    WHEN 'soybeans'::text THEN 'beans'::text
                    WHEN 'bean'::text THEN 'beans'::text
                    WHEN 'beans'::text THEN 'beans'::text
                    ELSE lower(COALESCE(p.crop, ''::text))
                END), r_1.customer_id, (COALESCE(r_1.package_type, 'bag'::text))
        ), replanted AS (
         SELECT rp.user_id,
            rp.season_year,
                CASE lower(COALESCE(p.crop, ''::text))
                    WHEN 'corn'::text THEN 'corn'::text
                    WHEN 'soybean'::text THEN 'beans'::text
                    WHEN 'soybeans'::text THEN 'beans'::text
                    WHEN 'bean'::text THEN 'beans'::text
                    WHEN 'beans'::text THEN 'beans'::text
                    ELSE lower(COALESCE(p.crop, ''::text))
                END AS crop_group,
            rp.customer_id,
            COALESCE(rp.package_type, 'bag'::text) AS package_type,
            sum(rp.units_replanted)::integer AS units_replanted
           FROM replants rp
             JOIN products p ON p.id = rp.product_id
          WHERE rp.user_id = auth.uid() AND COALESCE(p.crop, ''::text) <> 'packaging'::text
          GROUP BY rp.user_id, rp.season_year, (
                CASE lower(COALESCE(p.crop, ''::text))
                    WHEN 'corn'::text THEN 'corn'::text
                    WHEN 'soybean'::text THEN 'beans'::text
                    WHEN 'soybeans'::text THEN 'beans'::text
                    WHEN 'bean'::text THEN 'beans'::text
                    WHEN 'beans'::text THEN 'beans'::text
                    ELSE lower(COALESCE(p.crop, ''::text))
                END), rp.customer_id, (COALESCE(rp.package_type, 'bag'::text))
        ), keys AS (
         SELECT delivered.user_id,
            delivered.season_year,
            delivered.crop_group,
            delivered.customer_id,
            delivered.package_type
           FROM delivered
        UNION
         SELECT returned.user_id,
            returned.season_year,
            returned.crop_group,
            returned.customer_id,
            returned.package_type
           FROM returned
        UNION
         SELECT replanted.user_id,
            replanted.season_year,
            replanted.crop_group,
            replanted.customer_id,
            replanted.package_type
           FROM replanted
        )
 SELECT k.user_id,
    k.season_year,
    k.crop_group,
    k.customer_id,
    c.customer_name,
    c.farm_name,
    k.package_type,
    COALESCE(d.units_delivered, 0) AS units_delivered,
    COALESCE(r.units_returned, 0) AS units_returned,
    COALESCE(rep.units_replanted, 0) AS units_replanted,
    COALESCE(d.units_delivered, 0) + COALESCE(rep.units_replanted, 0) - COALESCE(r.units_returned, 0) AS net_units
   FROM keys k
     JOIN customers c ON c.id = k.customer_id
     LEFT JOIN delivered d ON d.user_id = k.user_id AND d.season_year = k.season_year AND d.crop_group = k.crop_group AND d.customer_id = k.customer_id AND d.package_type = k.package_type
     LEFT JOIN returned r ON r.user_id = k.user_id AND r.season_year = k.season_year AND r.crop_group = k.crop_group AND r.customer_id = k.customer_id AND r.package_type = k.package_type
     LEFT JOIN replanted rep ON rep.user_id = k.user_id AND rep.season_year = k.season_year AND rep.crop_group = k.crop_group AND rep.customer_id = k.customer_id AND rep.package_type = k.package_type;

create view public.v_agent_bayer_shipments as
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
    seed_size,
    package_type,
    units_received,
    is_verified,
    verified_at,
    verified_by,
    created_at,
    updated_at
   FROM v_bayer_shipments;

create view public.v_agent_customer_orders as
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
    seed_size,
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

create view public.v_agent_order_fulfillment as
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
    seed_size,
    package_type,
    ordered_units,
    delivered_units,
    returned_units,
    replanted_units,
    net_units,
    is_complete
   FROM v_delivery_customer_order_status;

create view public.v_all_seasons as
 SELECT v_pricing_seasons.season_year
   FROM v_pricing_seasons
UNION
 SELECT DISTINCT orders.season_year
   FROM orders
  WHERE orders.user_id = auth.uid()
UNION
 SELECT DISTINCT deliveries.season_year
   FROM deliveries
  WHERE deliveries.user_id = auth.uid()
UNION
 SELECT DISTINCT returns.season_year
   FROM returns
  WHERE returns.user_id = auth.uid()
UNION
 SELECT DISTINCT replants.season_year
   FROM replants
  WHERE replants.user_id = auth.uid()
UNION
 SELECT DISTINCT s.season_year
   FROM bayer_shipments s
  WHERE s.user_id = auth.uid()
  ORDER BY 1 DESC;

create view public.v_delivery_headers_this_season as
 SELECT h.id AS header_id,
    h.delivery_date,
    h.season_year,
    h.customer_id,
    c.customer_name,
    h.notes,
    count(d.id)::integer AS item_count,
    COALESCE(sum(d.units_delivered), 0::bigint)::integer AS total_units,
    h.created_at,
    h.updated_at
   FROM delivery_headers h
     JOIN customers c ON c.id = h.customer_id
     LEFT JOIN deliveries d ON d.delivery_header_id = h.id
  WHERE h.season_year = (( SELECT max(v_pricing_seasons.season_year) AS max
           FROM v_pricing_seasons)) AND h.user_id = auth.uid()
  GROUP BY h.id, h.delivery_date, h.season_year, h.customer_id, c.customer_name, h.notes, h.created_at, h.updated_at;

create view public.v_agent_staged_deliveries as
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
    seed_size,
    package_type,
    units_staged,
    created_at
   FROM v_staged_deliveries
  WHERE status = 'in_progress'::text;

create view public.v_agent_pricing as
 SELECT season_year,
    product_id,
    product_name,
    crop,
    chu,
    seed_trait,
    treatment_id,
    treatment_name,
    retail_price AS retail_price_per_unit,
    break_even_price AS break_even_price_per_unit,
        CASE
            WHEN break_even_price IS NOT NULL THEN round(retail_price - break_even_price, 2)
            ELSE NULL::numeric
        END AS margin_per_unit,
        CASE
            WHEN retail_price > 0::numeric AND break_even_price IS NOT NULL THEN round((retail_price - break_even_price) / retail_price * 100::numeric, 2)
            ELSE NULL::numeric
        END AS margin_pct
   FROM v_pricing_options po;

create view public.v_deliveries_this_season as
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
    d.seed_size,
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

create view public.v_on_hand_inventory_wide as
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

create view public.v_inventory_print_sheet as
 SELECT v.product_id,
    p.crop,
    v.product_name,
    v.treatment_id,
    v.treatment_name,
    v.seed_size,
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
        END), v.product_name, v.treatment_name, v.seed_size, v.package_type;

create view public.v_agent_inventory as
 SELECT product_id,
    product_name,
    treatment_id,
    treatment_name,
    seed_size,
    units_received,
    units_delivered,
    units_replanted,
    units_returned,
    units_on_hand,
    package_type,
    units_staged,
    available_units
   FROM v_on_hand_inventory;

create view public.v_crop_customer_movement_totals as
 SELECT user_id,
    season_year,
    crop_group,
    sum(units_delivered)::integer AS total_units_delivered,
    sum(units_returned)::integer AS total_units_returned,
    sum(units_replanted)::integer AS total_units_replanted,
    sum(net_units)::integer AS total_net_units,
    count(DISTINCT customer_id)::integer AS customer_count,
    count(DISTINCT package_type)::integer AS package_count
   FROM v_crop_customer_movement_summary
  GROUP BY user_id, season_year, crop_group;

grant SELECT on public.v_pricing_break_even_wide to authenticated;

grant SELECT on public.v_pricing_break_even_wide to anon;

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

grant INSERT on public.customers to authenticated;

grant SELECT on public.customers to authenticated;

grant UPDATE on public.customers to authenticated;

grant DELETE on public.customers to authenticated;

grant SELECT on public.v_pricing_sheet_wide to authenticated;

grant SELECT on public.v_pricing_sheet_wide to anon;

grant SELECT on public.v_pricing_sheet to authenticated;

grant SELECT on public.v_pricing_sheet to anon;

grant INSERT on public.order_items to authenticated;

grant SELECT on public.order_items to authenticated;

grant UPDATE on public.order_items to authenticated;

grant DELETE on public.order_items to authenticated;

grant INSERT on public.invoice_adjustment_checks to authenticated;

grant SELECT on public.invoice_adjustment_checks to authenticated;

grant UPDATE on public.invoice_adjustment_checks to authenticated;

grant DELETE on public.invoice_adjustment_checks to authenticated;

grant SELECT on public.treatments to anon;

grant SELECT on public.treatments to authenticated;

grant SELECT on public.pricing to anon;

grant SELECT on public.pricing to authenticated;

grant INSERT on public.v_bayer_shipments_headers to anon;

grant SELECT on public.v_bayer_shipments_headers to anon;

grant UPDATE on public.v_bayer_shipments_headers to anon;

grant DELETE on public.v_bayer_shipments_headers to anon;

grant TRUNCATE on public.v_bayer_shipments_headers to anon;

grant REFERENCES on public.v_bayer_shipments_headers to anon;

grant TRIGGER on public.v_bayer_shipments_headers to anon;

grant INSERT on public.v_bayer_shipments_headers to authenticated;

grant SELECT on public.v_bayer_shipments_headers to authenticated;

grant UPDATE on public.v_bayer_shipments_headers to authenticated;

grant DELETE on public.v_bayer_shipments_headers to authenticated;

grant TRUNCATE on public.v_bayer_shipments_headers to authenticated;

grant REFERENCES on public.v_bayer_shipments_headers to authenticated;

grant TRIGGER on public.v_bayer_shipments_headers to authenticated;

grant SELECT on public.products to anon;

grant SELECT on public.products to authenticated;

grant INSERT on public.deliveries to authenticated;

grant SELECT on public.deliveries to authenticated;

grant UPDATE on public.deliveries to authenticated;

grant DELETE on public.deliveries to authenticated;

grant INSERT on public.orders to authenticated;

grant SELECT on public.orders to authenticated;

grant UPDATE on public.orders to authenticated;

grant DELETE on public.orders to authenticated;

grant INSERT on public.replants to authenticated;

grant SELECT on public.replants to authenticated;

grant UPDATE on public.replants to authenticated;

grant DELETE on public.replants to authenticated;

grant SELECT on public.v_pricing_options to authenticated;

grant SELECT on public.v_pricing_options to anon;

grant INSERT on public.bayer_shipments to authenticated;

grant SELECT on public.bayer_shipments to authenticated;

grant UPDATE on public.bayer_shipments to authenticated;

grant DELETE on public.bayer_shipments to authenticated;

grant INSERT on public.bayer_shipment_items to authenticated;

grant SELECT on public.bayer_shipment_items to authenticated;

grant UPDATE on public.bayer_shipment_items to authenticated;

grant DELETE on public.bayer_shipment_items to authenticated;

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

grant SELECT on public.v_current_season to authenticated;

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

grant SELECT on public.v_pricing_seasons to authenticated;

grant SELECT on public.v_pricing_seasons to anon;

grant INSERT on public.returns to authenticated;

grant SELECT on public.returns to authenticated;

grant UPDATE on public.returns to authenticated;

grant DELETE on public.returns to authenticated;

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

grant INSERT on public.agent_threads to anon;

grant SELECT on public.agent_threads to anon;

grant UPDATE on public.agent_threads to anon;

grant DELETE on public.agent_threads to anon;

grant TRUNCATE on public.agent_threads to anon;

grant REFERENCES on public.agent_threads to anon;

grant TRIGGER on public.agent_threads to anon;

grant INSERT on public.agent_threads to authenticated;

grant SELECT on public.agent_threads to authenticated;

grant UPDATE on public.agent_threads to authenticated;

grant DELETE on public.agent_threads to authenticated;

grant TRUNCATE on public.agent_threads to authenticated;

grant REFERENCES on public.agent_threads to authenticated;

grant TRIGGER on public.agent_threads to authenticated;

grant INSERT on public.agent_tool_calls to anon;

grant SELECT on public.agent_tool_calls to anon;

grant UPDATE on public.agent_tool_calls to anon;

grant DELETE on public.agent_tool_calls to anon;

grant TRUNCATE on public.agent_tool_calls to anon;

grant REFERENCES on public.agent_tool_calls to anon;

grant TRIGGER on public.agent_tool_calls to anon;

grant INSERT on public.agent_tool_calls to authenticated;

grant SELECT on public.agent_tool_calls to authenticated;

grant UPDATE on public.agent_tool_calls to authenticated;

grant DELETE on public.agent_tool_calls to authenticated;

grant TRUNCATE on public.agent_tool_calls to authenticated;

grant REFERENCES on public.agent_tool_calls to authenticated;

grant TRIGGER on public.agent_tool_calls to authenticated;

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

grant INSERT on public.agent_messages to anon;

grant SELECT on public.agent_messages to anon;

grant UPDATE on public.agent_messages to anon;

grant DELETE on public.agent_messages to anon;

grant TRUNCATE on public.agent_messages to anon;

grant REFERENCES on public.agent_messages to anon;

grant TRIGGER on public.agent_messages to anon;

grant INSERT on public.agent_messages to authenticated;

grant SELECT on public.agent_messages to authenticated;

grant UPDATE on public.agent_messages to authenticated;

grant DELETE on public.agent_messages to authenticated;

grant TRUNCATE on public.agent_messages to authenticated;

grant REFERENCES on public.agent_messages to authenticated;

grant TRIGGER on public.agent_messages to authenticated;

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

grant INSERT on public.delivery_headers to anon;

grant SELECT on public.delivery_headers to anon;

grant UPDATE on public.delivery_headers to anon;

grant DELETE on public.delivery_headers to anon;

grant TRUNCATE on public.delivery_headers to anon;

grant REFERENCES on public.delivery_headers to anon;

grant TRIGGER on public.delivery_headers to anon;

grant INSERT on public.delivery_headers to authenticated;

grant SELECT on public.delivery_headers to authenticated;

grant UPDATE on public.delivery_headers to authenticated;

grant DELETE on public.delivery_headers to authenticated;

grant TRUNCATE on public.delivery_headers to authenticated;

grant REFERENCES on public.delivery_headers to authenticated;

grant TRIGGER on public.delivery_headers to authenticated;

grant INSERT on public.staged_deliveries to anon;

grant SELECT on public.staged_deliveries to anon;

grant UPDATE on public.staged_deliveries to anon;

grant DELETE on public.staged_deliveries to anon;

grant TRUNCATE on public.staged_deliveries to anon;

grant REFERENCES on public.staged_deliveries to anon;

grant TRIGGER on public.staged_deliveries to anon;

grant INSERT on public.staged_deliveries to authenticated;

grant SELECT on public.staged_deliveries to authenticated;

grant UPDATE on public.staged_deliveries to authenticated;

grant DELETE on public.staged_deliveries to authenticated;

grant TRUNCATE on public.staged_deliveries to authenticated;

grant REFERENCES on public.staged_deliveries to authenticated;

grant TRIGGER on public.staged_deliveries to authenticated;

grant INSERT on public.v_orders_this_season to anon;

grant SELECT on public.v_orders_this_season to anon;

grant UPDATE on public.v_orders_this_season to anon;

grant DELETE on public.v_orders_this_season to anon;

grant TRUNCATE on public.v_orders_this_season to anon;

grant REFERENCES on public.v_orders_this_season to anon;

grant TRIGGER on public.v_orders_this_season to anon;

grant INSERT on public.v_orders_this_season to authenticated;

grant SELECT on public.v_orders_this_season to authenticated;

grant UPDATE on public.v_orders_this_season to authenticated;

grant DELETE on public.v_orders_this_season to authenticated;

grant TRUNCATE on public.v_orders_this_season to authenticated;

grant REFERENCES on public.v_orders_this_season to authenticated;

grant TRIGGER on public.v_orders_this_season to authenticated;

grant INSERT on public.staged_delivery_items to anon;

grant SELECT on public.staged_delivery_items to anon;

grant UPDATE on public.staged_delivery_items to anon;

grant DELETE on public.staged_delivery_items to anon;

grant TRUNCATE on public.staged_delivery_items to anon;

grant REFERENCES on public.staged_delivery_items to anon;

grant TRIGGER on public.staged_delivery_items to anon;

grant INSERT on public.staged_delivery_items to authenticated;

grant SELECT on public.staged_delivery_items to authenticated;

grant UPDATE on public.staged_delivery_items to authenticated;

grant DELETE on public.staged_delivery_items to authenticated;

grant TRUNCATE on public.staged_delivery_items to authenticated;

grant REFERENCES on public.staged_delivery_items to authenticated;

grant TRIGGER on public.staged_delivery_items to authenticated;

grant INSERT on public.v_dashboard_kpis_by_season to anon;

grant SELECT on public.v_dashboard_kpis_by_season to anon;

grant UPDATE on public.v_dashboard_kpis_by_season to anon;

grant DELETE on public.v_dashboard_kpis_by_season to anon;

grant TRUNCATE on public.v_dashboard_kpis_by_season to anon;

grant REFERENCES on public.v_dashboard_kpis_by_season to anon;

grant TRIGGER on public.v_dashboard_kpis_by_season to anon;

grant INSERT on public.v_dashboard_kpis_by_season to authenticated;

grant SELECT on public.v_dashboard_kpis_by_season to authenticated;

grant UPDATE on public.v_dashboard_kpis_by_season to authenticated;

grant DELETE on public.v_dashboard_kpis_by_season to authenticated;

grant TRUNCATE on public.v_dashboard_kpis_by_season to authenticated;

grant REFERENCES on public.v_dashboard_kpis_by_season to authenticated;

grant TRIGGER on public.v_dashboard_kpis_by_season to authenticated;

grant INSERT on public.v_dashboard_kpis_by_season_crop to anon;

grant SELECT on public.v_dashboard_kpis_by_season_crop to anon;

grant UPDATE on public.v_dashboard_kpis_by_season_crop to anon;

grant DELETE on public.v_dashboard_kpis_by_season_crop to anon;

grant TRUNCATE on public.v_dashboard_kpis_by_season_crop to anon;

grant REFERENCES on public.v_dashboard_kpis_by_season_crop to anon;

grant TRIGGER on public.v_dashboard_kpis_by_season_crop to anon;

grant INSERT on public.v_dashboard_kpis_by_season_crop to authenticated;

grant SELECT on public.v_dashboard_kpis_by_season_crop to authenticated;

grant UPDATE on public.v_dashboard_kpis_by_season_crop to authenticated;

grant DELETE on public.v_dashboard_kpis_by_season_crop to authenticated;

grant TRUNCATE on public.v_dashboard_kpis_by_season_crop to authenticated;

grant REFERENCES on public.v_dashboard_kpis_by_season_crop to authenticated;

grant TRIGGER on public.v_dashboard_kpis_by_season_crop to authenticated;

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

grant INSERT on public.v_dashboard_crop_summary_by_season to anon;

grant SELECT on public.v_dashboard_crop_summary_by_season to anon;

grant UPDATE on public.v_dashboard_crop_summary_by_season to anon;

grant DELETE on public.v_dashboard_crop_summary_by_season to anon;

grant TRUNCATE on public.v_dashboard_crop_summary_by_season to anon;

grant REFERENCES on public.v_dashboard_crop_summary_by_season to anon;

grant TRIGGER on public.v_dashboard_crop_summary_by_season to anon;

grant INSERT on public.v_dashboard_crop_summary_by_season to authenticated;

grant SELECT on public.v_dashboard_crop_summary_by_season to authenticated;

grant UPDATE on public.v_dashboard_crop_summary_by_season to authenticated;

grant DELETE on public.v_dashboard_crop_summary_by_season to authenticated;

grant TRUNCATE on public.v_dashboard_crop_summary_by_season to authenticated;

grant REFERENCES on public.v_dashboard_crop_summary_by_season to authenticated;

grant TRIGGER on public.v_dashboard_crop_summary_by_season to authenticated;

grant INSERT on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant SELECT on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant UPDATE on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant DELETE on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant TRUNCATE on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant REFERENCES on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant TRIGGER on public.v_dashboard_treatment_mix_by_season_crop to anon;

grant INSERT on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant SELECT on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant UPDATE on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant DELETE on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant TRUNCATE on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant REFERENCES on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant TRIGGER on public.v_dashboard_treatment_mix_by_season_crop to authenticated;

grant INSERT on public.bayer_year_end_verifications to anon;

grant SELECT on public.bayer_year_end_verifications to anon;

grant UPDATE on public.bayer_year_end_verifications to anon;

grant DELETE on public.bayer_year_end_verifications to anon;

grant TRUNCATE on public.bayer_year_end_verifications to anon;

grant REFERENCES on public.bayer_year_end_verifications to anon;

grant TRIGGER on public.bayer_year_end_verifications to anon;

grant INSERT on public.bayer_year_end_verifications to authenticated;

grant SELECT on public.bayer_year_end_verifications to authenticated;

grant UPDATE on public.bayer_year_end_verifications to authenticated;

grant DELETE on public.bayer_year_end_verifications to authenticated;

grant TRUNCATE on public.bayer_year_end_verifications to authenticated;

grant REFERENCES on public.bayer_year_end_verifications to authenticated;

grant TRIGGER on public.bayer_year_end_verifications to authenticated;

grant INSERT on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant SELECT on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant UPDATE on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant DELETE on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant TRUNCATE on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant REFERENCES on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant TRIGGER on public.v_dashboard_customer_volume_buckets_by_season_crop to anon;

grant INSERT on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant SELECT on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant UPDATE on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant DELETE on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant TRUNCATE on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant REFERENCES on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant TRIGGER on public.v_dashboard_customer_volume_buckets_by_season_crop to authenticated;

grant INSERT on public.v_all_seasons to anon;

grant SELECT on public.v_all_seasons to anon;

grant UPDATE on public.v_all_seasons to anon;

grant DELETE on public.v_all_seasons to anon;

grant TRUNCATE on public.v_all_seasons to anon;

grant REFERENCES on public.v_all_seasons to anon;

grant TRIGGER on public.v_all_seasons to anon;

grant INSERT on public.v_all_seasons to authenticated;

grant SELECT on public.v_all_seasons to authenticated;

grant UPDATE on public.v_all_seasons to authenticated;

grant DELETE on public.v_all_seasons to authenticated;

grant TRUNCATE on public.v_all_seasons to authenticated;

grant REFERENCES on public.v_all_seasons to authenticated;

grant TRIGGER on public.v_all_seasons to authenticated;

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

grant INSERT on public.v_delivery_headers_this_season to anon;

grant SELECT on public.v_delivery_headers_this_season to anon;

grant UPDATE on public.v_delivery_headers_this_season to anon;

grant DELETE on public.v_delivery_headers_this_season to anon;

grant TRUNCATE on public.v_delivery_headers_this_season to anon;

grant REFERENCES on public.v_delivery_headers_this_season to anon;

grant TRIGGER on public.v_delivery_headers_this_season to anon;

grant INSERT on public.v_delivery_headers_this_season to authenticated;

grant SELECT on public.v_delivery_headers_this_season to authenticated;

grant UPDATE on public.v_delivery_headers_this_season to authenticated;

grant DELETE on public.v_delivery_headers_this_season to authenticated;

grant TRUNCATE on public.v_delivery_headers_this_season to authenticated;

grant REFERENCES on public.v_delivery_headers_this_season to authenticated;

grant TRIGGER on public.v_delivery_headers_this_season to authenticated;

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

grant INSERT on public.v_agent_pricing to anon;

grant SELECT on public.v_agent_pricing to anon;

grant UPDATE on public.v_agent_pricing to anon;

grant DELETE on public.v_agent_pricing to anon;

grant TRUNCATE on public.v_agent_pricing to anon;

grant REFERENCES on public.v_agent_pricing to anon;

grant TRIGGER on public.v_agent_pricing to anon;

grant INSERT on public.v_agent_pricing to authenticated;

grant SELECT on public.v_agent_pricing to authenticated;

grant UPDATE on public.v_agent_pricing to authenticated;

grant DELETE on public.v_agent_pricing to authenticated;

grant TRUNCATE on public.v_agent_pricing to authenticated;

grant REFERENCES on public.v_agent_pricing to authenticated;

grant TRIGGER on public.v_agent_pricing to authenticated;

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

grant INSERT on public.v_year_end_adjustments to anon;

grant SELECT on public.v_year_end_adjustments to anon;

grant UPDATE on public.v_year_end_adjustments to anon;

grant DELETE on public.v_year_end_adjustments to anon;

grant TRUNCATE on public.v_year_end_adjustments to anon;

grant REFERENCES on public.v_year_end_adjustments to anon;

grant TRIGGER on public.v_year_end_adjustments to anon;

grant INSERT on public.v_year_end_adjustments to authenticated;

grant SELECT on public.v_year_end_adjustments to authenticated;

grant UPDATE on public.v_year_end_adjustments to authenticated;

grant DELETE on public.v_year_end_adjustments to authenticated;

grant TRUNCATE on public.v_year_end_adjustments to authenticated;

grant REFERENCES on public.v_year_end_adjustments to authenticated;

grant TRIGGER on public.v_year_end_adjustments to authenticated;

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

grant INSERT on public.v_customer_adjustment_report_packaging to anon;

grant SELECT on public.v_customer_adjustment_report_packaging to anon;

grant UPDATE on public.v_customer_adjustment_report_packaging to anon;

grant DELETE on public.v_customer_adjustment_report_packaging to anon;

grant TRUNCATE on public.v_customer_adjustment_report_packaging to anon;

grant REFERENCES on public.v_customer_adjustment_report_packaging to anon;

grant TRIGGER on public.v_customer_adjustment_report_packaging to anon;

grant INSERT on public.v_customer_adjustment_report_packaging to authenticated;

grant SELECT on public.v_customer_adjustment_report_packaging to authenticated;

grant UPDATE on public.v_customer_adjustment_report_packaging to authenticated;

grant DELETE on public.v_customer_adjustment_report_packaging to authenticated;

grant TRUNCATE on public.v_customer_adjustment_report_packaging to authenticated;

grant REFERENCES on public.v_customer_adjustment_report_packaging to authenticated;

grant TRIGGER on public.v_customer_adjustment_report_packaging to authenticated;

grant INSERT on public.v_customer_adjustment_report_packaging_detail to anon;

grant SELECT on public.v_customer_adjustment_report_packaging_detail to anon;

grant UPDATE on public.v_customer_adjustment_report_packaging_detail to anon;

grant DELETE on public.v_customer_adjustment_report_packaging_detail to anon;

grant TRUNCATE on public.v_customer_adjustment_report_packaging_detail to anon;

grant REFERENCES on public.v_customer_adjustment_report_packaging_detail to anon;

grant TRIGGER on public.v_customer_adjustment_report_packaging_detail to anon;

grant INSERT on public.v_customer_adjustment_report_packaging_detail to authenticated;

grant SELECT on public.v_customer_adjustment_report_packaging_detail to authenticated;

grant UPDATE on public.v_customer_adjustment_report_packaging_detail to authenticated;

grant DELETE on public.v_customer_adjustment_report_packaging_detail to authenticated;

grant TRUNCATE on public.v_customer_adjustment_report_packaging_detail to authenticated;

grant REFERENCES on public.v_customer_adjustment_report_packaging_detail to authenticated;

grant TRIGGER on public.v_customer_adjustment_report_packaging_detail to authenticated;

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

grant INSERT on public.v_crop_customer_movement_summary to anon;

grant SELECT on public.v_crop_customer_movement_summary to anon;

grant UPDATE on public.v_crop_customer_movement_summary to anon;

grant DELETE on public.v_crop_customer_movement_summary to anon;

grant TRUNCATE on public.v_crop_customer_movement_summary to anon;

grant REFERENCES on public.v_crop_customer_movement_summary to anon;

grant TRIGGER on public.v_crop_customer_movement_summary to anon;

grant INSERT on public.v_crop_customer_movement_summary to authenticated;

grant SELECT on public.v_crop_customer_movement_summary to authenticated;

grant UPDATE on public.v_crop_customer_movement_summary to authenticated;

grant DELETE on public.v_crop_customer_movement_summary to authenticated;

grant TRUNCATE on public.v_crop_customer_movement_summary to authenticated;

grant REFERENCES on public.v_crop_customer_movement_summary to authenticated;

grant TRIGGER on public.v_crop_customer_movement_summary to authenticated;

grant INSERT on public.v_crop_customer_movement_totals to anon;

grant SELECT on public.v_crop_customer_movement_totals to anon;

grant UPDATE on public.v_crop_customer_movement_totals to anon;

grant DELETE on public.v_crop_customer_movement_totals to anon;

grant TRUNCATE on public.v_crop_customer_movement_totals to anon;

grant REFERENCES on public.v_crop_customer_movement_totals to anon;

grant TRIGGER on public.v_crop_customer_movement_totals to anon;

grant INSERT on public.v_crop_customer_movement_totals to authenticated;

grant SELECT on public.v_crop_customer_movement_totals to authenticated;

grant UPDATE on public.v_crop_customer_movement_totals to authenticated;

grant DELETE on public.v_crop_customer_movement_totals to authenticated;

grant TRUNCATE on public.v_crop_customer_movement_totals to authenticated;

grant REFERENCES on public.v_crop_customer_movement_totals to authenticated;

grant TRIGGER on public.v_crop_customer_movement_totals to authenticated;

-- Catalog-preserved grants for the synthetic bootstrap; no production writes.
grant INSERT on public.v_pricing_break_even_wide to service_role;
grant SELECT on public.v_pricing_break_even_wide to service_role;
grant UPDATE on public.v_pricing_break_even_wide to service_role;
grant DELETE on public.v_pricing_break_even_wide to service_role;
grant TRUNCATE on public.v_pricing_break_even_wide to service_role;
grant REFERENCES on public.v_pricing_break_even_wide to service_role;
grant TRIGGER on public.v_pricing_break_even_wide to service_role;
grant INSERT on public.v_delivery_customer_order_status to service_role;
grant SELECT on public.v_delivery_customer_order_status to service_role;
grant UPDATE on public.v_delivery_customer_order_status to service_role;
grant DELETE on public.v_delivery_customer_order_status to service_role;
grant TRUNCATE on public.v_delivery_customer_order_status to service_role;
grant REFERENCES on public.v_delivery_customer_order_status to service_role;
grant TRIGGER on public.v_delivery_customer_order_status to service_role;
grant INSERT on public.customers to service_role;
grant SELECT on public.customers to service_role;
grant UPDATE on public.customers to service_role;
grant DELETE on public.customers to service_role;
grant TRUNCATE on public.customers to service_role;
grant REFERENCES on public.customers to service_role;
grant TRIGGER on public.customers to service_role;
grant INSERT on public.v_pricing_sheet_wide to service_role;
grant SELECT on public.v_pricing_sheet_wide to service_role;
grant UPDATE on public.v_pricing_sheet_wide to service_role;
grant DELETE on public.v_pricing_sheet_wide to service_role;
grant TRUNCATE on public.v_pricing_sheet_wide to service_role;
grant REFERENCES on public.v_pricing_sheet_wide to service_role;
grant TRIGGER on public.v_pricing_sheet_wide to service_role;
grant INSERT on public.v_pricing_sheet to service_role;
grant SELECT on public.v_pricing_sheet to service_role;
grant UPDATE on public.v_pricing_sheet to service_role;
grant DELETE on public.v_pricing_sheet to service_role;
grant TRUNCATE on public.v_pricing_sheet to service_role;
grant REFERENCES on public.v_pricing_sheet to service_role;
grant TRIGGER on public.v_pricing_sheet to service_role;
grant INSERT on public.order_items to service_role;
grant SELECT on public.order_items to service_role;
grant UPDATE on public.order_items to service_role;
grant DELETE on public.order_items to service_role;
grant TRUNCATE on public.order_items to service_role;
grant REFERENCES on public.order_items to service_role;
grant TRIGGER on public.order_items to service_role;
grant INSERT on public.invoice_adjustment_checks to service_role;
grant SELECT on public.invoice_adjustment_checks to service_role;
grant UPDATE on public.invoice_adjustment_checks to service_role;
grant DELETE on public.invoice_adjustment_checks to service_role;
grant TRUNCATE on public.invoice_adjustment_checks to service_role;
grant REFERENCES on public.invoice_adjustment_checks to service_role;
grant TRIGGER on public.invoice_adjustment_checks to service_role;
grant INSERT on public.treatments to service_role;
grant SELECT on public.treatments to service_role;
grant UPDATE on public.treatments to service_role;
grant DELETE on public.treatments to service_role;
grant TRUNCATE on public.treatments to service_role;
grant REFERENCES on public.treatments to service_role;
grant TRIGGER on public.treatments to service_role;
grant INSERT on public.pricing to service_role;
grant SELECT on public.pricing to service_role;
grant UPDATE on public.pricing to service_role;
grant DELETE on public.pricing to service_role;
grant TRUNCATE on public.pricing to service_role;
grant REFERENCES on public.pricing to service_role;
grant TRIGGER on public.pricing to service_role;
grant INSERT on public.v_bayer_shipments_headers to service_role;
grant SELECT on public.v_bayer_shipments_headers to service_role;
grant UPDATE on public.v_bayer_shipments_headers to service_role;
grant DELETE on public.v_bayer_shipments_headers to service_role;
grant TRUNCATE on public.v_bayer_shipments_headers to service_role;
grant REFERENCES on public.v_bayer_shipments_headers to service_role;
grant TRIGGER on public.v_bayer_shipments_headers to service_role;
grant INSERT on public.products to service_role;
grant SELECT on public.products to service_role;
grant UPDATE on public.products to service_role;
grant DELETE on public.products to service_role;
grant TRUNCATE on public.products to service_role;
grant REFERENCES on public.products to service_role;
grant TRIGGER on public.products to service_role;
grant INSERT on public.deliveries to service_role;
grant SELECT on public.deliveries to service_role;
grant UPDATE on public.deliveries to service_role;
grant DELETE on public.deliveries to service_role;
grant TRUNCATE on public.deliveries to service_role;
grant REFERENCES on public.deliveries to service_role;
grant TRIGGER on public.deliveries to service_role;
grant INSERT on public.orders to service_role;
grant SELECT on public.orders to service_role;
grant UPDATE on public.orders to service_role;
grant DELETE on public.orders to service_role;
grant TRUNCATE on public.orders to service_role;
grant REFERENCES on public.orders to service_role;
grant TRIGGER on public.orders to service_role;
grant INSERT on public.replants to service_role;
grant SELECT on public.replants to service_role;
grant UPDATE on public.replants to service_role;
grant DELETE on public.replants to service_role;
grant TRUNCATE on public.replants to service_role;
grant REFERENCES on public.replants to service_role;
grant TRIGGER on public.replants to service_role;
grant INSERT on public.v_pricing_options to service_role;
grant SELECT on public.v_pricing_options to service_role;
grant UPDATE on public.v_pricing_options to service_role;
grant DELETE on public.v_pricing_options to service_role;
grant TRUNCATE on public.v_pricing_options to service_role;
grant REFERENCES on public.v_pricing_options to service_role;
grant TRIGGER on public.v_pricing_options to service_role;
grant INSERT on public.bayer_shipments to service_role;
grant SELECT on public.bayer_shipments to service_role;
grant UPDATE on public.bayer_shipments to service_role;
grant DELETE on public.bayer_shipments to service_role;
grant TRUNCATE on public.bayer_shipments to service_role;
grant REFERENCES on public.bayer_shipments to service_role;
grant TRIGGER on public.bayer_shipments to service_role;
grant INSERT on public.bayer_shipment_items to service_role;
grant SELECT on public.bayer_shipment_items to service_role;
grant UPDATE on public.bayer_shipment_items to service_role;
grant DELETE on public.bayer_shipment_items to service_role;
grant TRUNCATE on public.bayer_shipment_items to service_role;
grant REFERENCES on public.bayer_shipment_items to service_role;
grant TRIGGER on public.bayer_shipment_items to service_role;
grant INSERT on public.v_bayer_shipments to service_role;
grant SELECT on public.v_bayer_shipments to service_role;
grant UPDATE on public.v_bayer_shipments to service_role;
grant DELETE on public.v_bayer_shipments to service_role;
grant TRUNCATE on public.v_bayer_shipments to service_role;
grant REFERENCES on public.v_bayer_shipments to service_role;
grant TRIGGER on public.v_bayer_shipments to service_role;
grant INSERT on public.v_current_season to service_role;
grant SELECT on public.v_current_season to service_role;
grant UPDATE on public.v_current_season to service_role;
grant DELETE on public.v_current_season to service_role;
grant TRUNCATE on public.v_current_season to service_role;
grant REFERENCES on public.v_current_season to service_role;
grant TRIGGER on public.v_current_season to service_role;
grant INSERT on public.v_bayer_year_end_totals to service_role;
grant SELECT on public.v_bayer_year_end_totals to service_role;
grant UPDATE on public.v_bayer_year_end_totals to service_role;
grant DELETE on public.v_bayer_year_end_totals to service_role;
grant TRUNCATE on public.v_bayer_year_end_totals to service_role;
grant REFERENCES on public.v_bayer_year_end_totals to service_role;
grant TRIGGER on public.v_bayer_year_end_totals to service_role;
grant INSERT on public.v_pricing_seasons to service_role;
grant SELECT on public.v_pricing_seasons to service_role;
grant UPDATE on public.v_pricing_seasons to service_role;
grant DELETE on public.v_pricing_seasons to service_role;
grant TRUNCATE on public.v_pricing_seasons to service_role;
grant REFERENCES on public.v_pricing_seasons to service_role;
grant TRIGGER on public.v_pricing_seasons to service_role;
grant INSERT on public.returns to service_role;
grant SELECT on public.returns to service_role;
grant UPDATE on public.returns to service_role;
grant DELETE on public.returns to service_role;
grant TRUNCATE on public.returns to service_role;
grant REFERENCES on public.returns to service_role;
grant TRIGGER on public.returns to service_role;
grant INSERT on public.v_returns_this_season to service_role;
grant SELECT on public.v_returns_this_season to service_role;
grant UPDATE on public.v_returns_this_season to service_role;
grant DELETE on public.v_returns_this_season to service_role;
grant TRUNCATE on public.v_returns_this_season to service_role;
grant REFERENCES on public.v_returns_this_season to service_role;
grant TRIGGER on public.v_returns_this_season to service_role;
grant INSERT on public.v_replants_this_season to service_role;
grant SELECT on public.v_replants_this_season to service_role;
grant UPDATE on public.v_replants_this_season to service_role;
grant DELETE on public.v_replants_this_season to service_role;
grant TRUNCATE on public.v_replants_this_season to service_role;
grant REFERENCES on public.v_replants_this_season to service_role;
grant TRIGGER on public.v_replants_this_season to service_role;
grant INSERT on public.v_agent_bayer_shipments to service_role;
grant SELECT on public.v_agent_bayer_shipments to service_role;
grant UPDATE on public.v_agent_bayer_shipments to service_role;
grant DELETE on public.v_agent_bayer_shipments to service_role;
grant TRUNCATE on public.v_agent_bayer_shipments to service_role;
grant REFERENCES on public.v_agent_bayer_shipments to service_role;
grant TRIGGER on public.v_agent_bayer_shipments to service_role;
grant INSERT on public.agent_threads to service_role;
grant SELECT on public.agent_threads to service_role;
grant UPDATE on public.agent_threads to service_role;
grant DELETE on public.agent_threads to service_role;
grant TRUNCATE on public.agent_threads to service_role;
grant REFERENCES on public.agent_threads to service_role;
grant TRIGGER on public.agent_threads to service_role;
grant INSERT on public.agent_tool_calls to service_role;
grant SELECT on public.agent_tool_calls to service_role;
grant UPDATE on public.agent_tool_calls to service_role;
grant DELETE on public.agent_tool_calls to service_role;
grant TRUNCATE on public.agent_tool_calls to service_role;
grant REFERENCES on public.agent_tool_calls to service_role;
grant TRIGGER on public.agent_tool_calls to service_role;
grant INSERT on public.v_agent_customer_orders to service_role;
grant SELECT on public.v_agent_customer_orders to service_role;
grant UPDATE on public.v_agent_customer_orders to service_role;
grant DELETE on public.v_agent_customer_orders to service_role;
grant TRUNCATE on public.v_agent_customer_orders to service_role;
grant REFERENCES on public.v_agent_customer_orders to service_role;
grant TRIGGER on public.v_agent_customer_orders to service_role;
grant INSERT on public.v_agent_order_fulfillment to service_role;
grant SELECT on public.v_agent_order_fulfillment to service_role;
grant UPDATE on public.v_agent_order_fulfillment to service_role;
grant DELETE on public.v_agent_order_fulfillment to service_role;
grant TRUNCATE on public.v_agent_order_fulfillment to service_role;
grant REFERENCES on public.v_agent_order_fulfillment to service_role;
grant TRIGGER on public.v_agent_order_fulfillment to service_role;
grant INSERT on public.agent_messages to service_role;
grant SELECT on public.agent_messages to service_role;
grant UPDATE on public.agent_messages to service_role;
grant DELETE on public.agent_messages to service_role;
grant TRUNCATE on public.agent_messages to service_role;
grant REFERENCES on public.agent_messages to service_role;
grant TRIGGER on public.agent_messages to service_role;
grant INSERT on public.v_agent_customer_deliveries to service_role;
grant SELECT on public.v_agent_customer_deliveries to service_role;
grant UPDATE on public.v_agent_customer_deliveries to service_role;
grant DELETE on public.v_agent_customer_deliveries to service_role;
grant TRUNCATE on public.v_agent_customer_deliveries to service_role;
grant REFERENCES on public.v_agent_customer_deliveries to service_role;
grant TRIGGER on public.v_agent_customer_deliveries to service_role;
grant INSERT on public.v_agent_customer_returns to service_role;
grant SELECT on public.v_agent_customer_returns to service_role;
grant UPDATE on public.v_agent_customer_returns to service_role;
grant DELETE on public.v_agent_customer_returns to service_role;
grant TRUNCATE on public.v_agent_customer_returns to service_role;
grant REFERENCES on public.v_agent_customer_returns to service_role;
grant TRIGGER on public.v_agent_customer_returns to service_role;
grant INSERT on public.v_agent_customer_replants to service_role;
grant SELECT on public.v_agent_customer_replants to service_role;
grant UPDATE on public.v_agent_customer_replants to service_role;
grant DELETE on public.v_agent_customer_replants to service_role;
grant TRUNCATE on public.v_agent_customer_replants to service_role;
grant REFERENCES on public.v_agent_customer_replants to service_role;
grant TRIGGER on public.v_agent_customer_replants to service_role;
grant INSERT on public.delivery_headers to service_role;
grant SELECT on public.delivery_headers to service_role;
grant UPDATE on public.delivery_headers to service_role;
grant DELETE on public.delivery_headers to service_role;
grant TRUNCATE on public.delivery_headers to service_role;
grant REFERENCES on public.delivery_headers to service_role;
grant TRIGGER on public.delivery_headers to service_role;
grant INSERT on public.staged_deliveries to service_role;
grant SELECT on public.staged_deliveries to service_role;
grant UPDATE on public.staged_deliveries to service_role;
grant DELETE on public.staged_deliveries to service_role;
grant TRUNCATE on public.staged_deliveries to service_role;
grant REFERENCES on public.staged_deliveries to service_role;
grant TRIGGER on public.staged_deliveries to service_role;
grant INSERT on public.v_orders_this_season to service_role;
grant SELECT on public.v_orders_this_season to service_role;
grant UPDATE on public.v_orders_this_season to service_role;
grant DELETE on public.v_orders_this_season to service_role;
grant TRUNCATE on public.v_orders_this_season to service_role;
grant REFERENCES on public.v_orders_this_season to service_role;
grant TRIGGER on public.v_orders_this_season to service_role;
grant INSERT on public.staged_delivery_items to service_role;
grant SELECT on public.staged_delivery_items to service_role;
grant UPDATE on public.staged_delivery_items to service_role;
grant DELETE on public.staged_delivery_items to service_role;
grant TRUNCATE on public.staged_delivery_items to service_role;
grant REFERENCES on public.staged_delivery_items to service_role;
grant TRIGGER on public.staged_delivery_items to service_role;
grant INSERT on public.v_dashboard_kpis_by_season to service_role;
grant SELECT on public.v_dashboard_kpis_by_season to service_role;
grant UPDATE on public.v_dashboard_kpis_by_season to service_role;
grant DELETE on public.v_dashboard_kpis_by_season to service_role;
grant TRUNCATE on public.v_dashboard_kpis_by_season to service_role;
grant REFERENCES on public.v_dashboard_kpis_by_season to service_role;
grant TRIGGER on public.v_dashboard_kpis_by_season to service_role;
grant INSERT on public.v_dashboard_kpis_by_season_crop to service_role;
grant SELECT on public.v_dashboard_kpis_by_season_crop to service_role;
grant UPDATE on public.v_dashboard_kpis_by_season_crop to service_role;
grant DELETE on public.v_dashboard_kpis_by_season_crop to service_role;
grant TRUNCATE on public.v_dashboard_kpis_by_season_crop to service_role;
grant REFERENCES on public.v_dashboard_kpis_by_season_crop to service_role;
grant TRIGGER on public.v_dashboard_kpis_by_season_crop to service_role;
grant INSERT on public.v_staged_deliveries to service_role;
grant SELECT on public.v_staged_deliveries to service_role;
grant UPDATE on public.v_staged_deliveries to service_role;
grant DELETE on public.v_staged_deliveries to service_role;
grant TRUNCATE on public.v_staged_deliveries to service_role;
grant REFERENCES on public.v_staged_deliveries to service_role;
grant TRIGGER on public.v_staged_deliveries to service_role;
grant INSERT on public.v_staged_inventory_by_item to service_role;
grant SELECT on public.v_staged_inventory_by_item to service_role;
grant UPDATE on public.v_staged_inventory_by_item to service_role;
grant DELETE on public.v_staged_inventory_by_item to service_role;
grant TRUNCATE on public.v_staged_inventory_by_item to service_role;
grant REFERENCES on public.v_staged_inventory_by_item to service_role;
grant TRIGGER on public.v_staged_inventory_by_item to service_role;
grant INSERT on public.v_dashboard_crop_summary_by_season to service_role;
grant SELECT on public.v_dashboard_crop_summary_by_season to service_role;
grant UPDATE on public.v_dashboard_crop_summary_by_season to service_role;
grant DELETE on public.v_dashboard_crop_summary_by_season to service_role;
grant TRUNCATE on public.v_dashboard_crop_summary_by_season to service_role;
grant REFERENCES on public.v_dashboard_crop_summary_by_season to service_role;
grant TRIGGER on public.v_dashboard_crop_summary_by_season to service_role;
grant INSERT on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant SELECT on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant UPDATE on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant DELETE on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant TRUNCATE on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant REFERENCES on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant TRIGGER on public.v_dashboard_treatment_mix_by_season_crop to service_role;
grant INSERT on public.bayer_year_end_verifications to service_role;
grant SELECT on public.bayer_year_end_verifications to service_role;
grant UPDATE on public.bayer_year_end_verifications to service_role;
grant DELETE on public.bayer_year_end_verifications to service_role;
grant TRUNCATE on public.bayer_year_end_verifications to service_role;
grant REFERENCES on public.bayer_year_end_verifications to service_role;
grant TRIGGER on public.bayer_year_end_verifications to service_role;
grant INSERT on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant SELECT on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant UPDATE on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant DELETE on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant TRUNCATE on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant REFERENCES on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant TRIGGER on public.v_dashboard_customer_volume_buckets_by_season_crop to service_role;
grant INSERT on public.v_all_seasons to service_role;
grant SELECT on public.v_all_seasons to service_role;
grant UPDATE on public.v_all_seasons to service_role;
grant DELETE on public.v_all_seasons to service_role;
grant TRUNCATE on public.v_all_seasons to service_role;
grant REFERENCES on public.v_all_seasons to service_role;
grant TRIGGER on public.v_all_seasons to service_role;
grant INSERT on public.v_agent_customer_current_season_orders to service_role;
grant SELECT on public.v_agent_customer_current_season_orders to service_role;
grant UPDATE on public.v_agent_customer_current_season_orders to service_role;
grant DELETE on public.v_agent_customer_current_season_orders to service_role;
grant TRUNCATE on public.v_agent_customer_current_season_orders to service_role;
grant REFERENCES on public.v_agent_customer_current_season_orders to service_role;
grant TRIGGER on public.v_agent_customer_current_season_orders to service_role;
grant INSERT on public.v_order_items_this_season to service_role;
grant SELECT on public.v_order_items_this_season to service_role;
grant UPDATE on public.v_order_items_this_season to service_role;
grant DELETE on public.v_order_items_this_season to service_role;
grant TRUNCATE on public.v_order_items_this_season to service_role;
grant REFERENCES on public.v_order_items_this_season to service_role;
grant TRIGGER on public.v_order_items_this_season to service_role;
grant INSERT on public.v_delivery_headers_this_season to service_role;
grant SELECT on public.v_delivery_headers_this_season to service_role;
grant UPDATE on public.v_delivery_headers_this_season to service_role;
grant DELETE on public.v_delivery_headers_this_season to service_role;
grant TRUNCATE on public.v_delivery_headers_this_season to service_role;
grant REFERENCES on public.v_delivery_headers_this_season to service_role;
grant TRIGGER on public.v_delivery_headers_this_season to service_role;
grant INSERT on public.v_customer_adjustment_report_deliveries to service_role;
grant SELECT on public.v_customer_adjustment_report_deliveries to service_role;
grant UPDATE on public.v_customer_adjustment_report_deliveries to service_role;
grant DELETE on public.v_customer_adjustment_report_deliveries to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_deliveries to service_role;
grant REFERENCES on public.v_customer_adjustment_report_deliveries to service_role;
grant TRIGGER on public.v_customer_adjustment_report_deliveries to service_role;
grant INSERT on public.v_agent_staged_deliveries to service_role;
grant SELECT on public.v_agent_staged_deliveries to service_role;
grant UPDATE on public.v_agent_staged_deliveries to service_role;
grant DELETE on public.v_agent_staged_deliveries to service_role;
grant TRUNCATE on public.v_agent_staged_deliveries to service_role;
grant REFERENCES on public.v_agent_staged_deliveries to service_role;
grant TRIGGER on public.v_agent_staged_deliveries to service_role;
grant INSERT on public.v_agent_pricing to service_role;
grant SELECT on public.v_agent_pricing to service_role;
grant UPDATE on public.v_agent_pricing to service_role;
grant DELETE on public.v_agent_pricing to service_role;
grant TRUNCATE on public.v_agent_pricing to service_role;
grant REFERENCES on public.v_agent_pricing to service_role;
grant TRIGGER on public.v_agent_pricing to service_role;
grant INSERT on public.v_deliveries_this_season to service_role;
grant SELECT on public.v_deliveries_this_season to service_role;
grant UPDATE on public.v_deliveries_this_season to service_role;
grant DELETE on public.v_deliveries_this_season to service_role;
grant TRUNCATE on public.v_deliveries_this_season to service_role;
grant REFERENCES on public.v_deliveries_this_season to service_role;
grant TRIGGER on public.v_deliveries_this_season to service_role;
grant INSERT on public.v_customer_adjustment_report_orders to service_role;
grant SELECT on public.v_customer_adjustment_report_orders to service_role;
grant UPDATE on public.v_customer_adjustment_report_orders to service_role;
grant DELETE on public.v_customer_adjustment_report_orders to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_orders to service_role;
grant REFERENCES on public.v_customer_adjustment_report_orders to service_role;
grant TRIGGER on public.v_customer_adjustment_report_orders to service_role;
grant INSERT on public.v_customer_adjustment_report_replants to service_role;
grant SELECT on public.v_customer_adjustment_report_replants to service_role;
grant UPDATE on public.v_customer_adjustment_report_replants to service_role;
grant DELETE on public.v_customer_adjustment_report_replants to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_replants to service_role;
grant REFERENCES on public.v_customer_adjustment_report_replants to service_role;
grant TRIGGER on public.v_customer_adjustment_report_replants to service_role;
grant INSERT on public.v_year_end_adjustments to service_role;
grant SELECT on public.v_year_end_adjustments to service_role;
grant UPDATE on public.v_year_end_adjustments to service_role;
grant DELETE on public.v_year_end_adjustments to service_role;
grant TRUNCATE on public.v_year_end_adjustments to service_role;
grant REFERENCES on public.v_year_end_adjustments to service_role;
grant TRIGGER on public.v_year_end_adjustments to service_role;
grant INSERT on public.v_customer_adjustment_report_returns to service_role;
grant SELECT on public.v_customer_adjustment_report_returns to service_role;
grant UPDATE on public.v_customer_adjustment_report_returns to service_role;
grant DELETE on public.v_customer_adjustment_report_returns to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_returns to service_role;
grant REFERENCES on public.v_customer_adjustment_report_returns to service_role;
grant TRIGGER on public.v_customer_adjustment_report_returns to service_role;
grant INSERT on public.v_customer_adjustment_report_summary to service_role;
grant SELECT on public.v_customer_adjustment_report_summary to service_role;
grant UPDATE on public.v_customer_adjustment_report_summary to service_role;
grant DELETE on public.v_customer_adjustment_report_summary to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_summary to service_role;
grant REFERENCES on public.v_customer_adjustment_report_summary to service_role;
grant TRIGGER on public.v_customer_adjustment_report_summary to service_role;
grant INSERT on public.v_customer_adjustment_report_packaging to service_role;
grant SELECT on public.v_customer_adjustment_report_packaging to service_role;
grant UPDATE on public.v_customer_adjustment_report_packaging to service_role;
grant DELETE on public.v_customer_adjustment_report_packaging to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_packaging to service_role;
grant REFERENCES on public.v_customer_adjustment_report_packaging to service_role;
grant TRIGGER on public.v_customer_adjustment_report_packaging to service_role;
grant INSERT on public.v_customer_adjustment_report_packaging_detail to service_role;
grant SELECT on public.v_customer_adjustment_report_packaging_detail to service_role;
grant UPDATE on public.v_customer_adjustment_report_packaging_detail to service_role;
grant DELETE on public.v_customer_adjustment_report_packaging_detail to service_role;
grant TRUNCATE on public.v_customer_adjustment_report_packaging_detail to service_role;
grant REFERENCES on public.v_customer_adjustment_report_packaging_detail to service_role;
grant TRIGGER on public.v_customer_adjustment_report_packaging_detail to service_role;
grant INSERT on public.v_on_hand_inventory to service_role;
grant SELECT on public.v_on_hand_inventory to service_role;
grant UPDATE on public.v_on_hand_inventory to service_role;
grant DELETE on public.v_on_hand_inventory to service_role;
grant TRUNCATE on public.v_on_hand_inventory to service_role;
grant REFERENCES on public.v_on_hand_inventory to service_role;
grant TRIGGER on public.v_on_hand_inventory to service_role;
grant INSERT on public.v_on_hand_inventory_wide to service_role;
grant SELECT on public.v_on_hand_inventory_wide to service_role;
grant UPDATE on public.v_on_hand_inventory_wide to service_role;
grant DELETE on public.v_on_hand_inventory_wide to service_role;
grant TRUNCATE on public.v_on_hand_inventory_wide to service_role;
grant REFERENCES on public.v_on_hand_inventory_wide to service_role;
grant TRIGGER on public.v_on_hand_inventory_wide to service_role;
grant INSERT on public.v_inventory_print_sheet to service_role;
grant SELECT on public.v_inventory_print_sheet to service_role;
grant UPDATE on public.v_inventory_print_sheet to service_role;
grant DELETE on public.v_inventory_print_sheet to service_role;
grant TRUNCATE on public.v_inventory_print_sheet to service_role;
grant REFERENCES on public.v_inventory_print_sheet to service_role;
grant TRIGGER on public.v_inventory_print_sheet to service_role;
grant INSERT on public.v_agent_inventory to service_role;
grant SELECT on public.v_agent_inventory to service_role;
grant UPDATE on public.v_agent_inventory to service_role;
grant DELETE on public.v_agent_inventory to service_role;
grant TRUNCATE on public.v_agent_inventory to service_role;
grant REFERENCES on public.v_agent_inventory to service_role;
grant TRIGGER on public.v_agent_inventory to service_role;
grant INSERT on public.v_crop_customer_movement_summary to service_role;
grant SELECT on public.v_crop_customer_movement_summary to service_role;
grant UPDATE on public.v_crop_customer_movement_summary to service_role;
grant DELETE on public.v_crop_customer_movement_summary to service_role;
grant TRUNCATE on public.v_crop_customer_movement_summary to service_role;
grant REFERENCES on public.v_crop_customer_movement_summary to service_role;
grant TRIGGER on public.v_crop_customer_movement_summary to service_role;
grant INSERT on public.v_crop_customer_movement_totals to service_role;
grant SELECT on public.v_crop_customer_movement_totals to service_role;
grant UPDATE on public.v_crop_customer_movement_totals to service_role;
grant DELETE on public.v_crop_customer_movement_totals to service_role;
grant TRUNCATE on public.v_crop_customer_movement_totals to service_role;
grant REFERENCES on public.v_crop_customer_movement_totals to service_role;
grant TRIGGER on public.v_crop_customer_movement_totals to service_role;
