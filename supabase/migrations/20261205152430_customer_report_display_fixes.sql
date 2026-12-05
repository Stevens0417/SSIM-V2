-- Review-only report display correction; does not change business rows.
-- Preserve existing view columns, invoker security, ownership and grants.
begin;
create or replace view public.v_customer_adjustment_report_deliveries with (security_invoker=true) as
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
  WHERE d.user_id = auth.uid() AND lower(p.crop) <> 'packaging'::text;

create or replace view public.v_customer_adjustment_report_orders with (security_invoker=true) as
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
    CASE WHEN oi.units <> 0 THEN oi.line_total_after_discounts_before_early_pay / oi.units::numeric ELSE 0::numeric END AS sale_price_per_unit,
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

create or replace view public.v_customer_adjustment_report_replants with (security_invoker=true) as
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
  WHERE rp.user_id = auth.uid() AND lower(p.crop) <> 'packaging'::text;

create or replace view public.v_customer_adjustment_report_returns with (security_invoker=true) as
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
  WHERE r.user_id = auth.uid() AND lower(p.crop) <> 'packaging'::text;

notify pgrst,'reload schema';
commit;

