import type { OrderItemPayload, OrderPayload } from "@/services/order.service";

// Database allowlists: richer UI/print objects must never reach the RPC ledger.
export function orderWriteHeader(o: OrderPayload): OrderPayload {
  return { order_date: o.order_date, customer_id: o.customer_id, season_year: o.season_year,
    brand_grower_pct: o.brand_grower_pct, early_pay_pct: o.early_pay_pct, notes: o.notes,
    subtotal_before_discounts: o.subtotal_before_discounts, brand_grower_discount_total: o.brand_grower_discount_total,
    tote_bulk_discount_total: o.tote_bulk_discount_total, subtotal_after_discounts_before_early_pay: o.subtotal_after_discounts_before_early_pay,
    early_pay_discount_total: o.early_pay_discount_total, total_after_all_discounts: o.total_after_all_discounts,
    total_profit: o.total_profit, avg_profit_per_unit: o.avg_profit_per_unit, total_units: o.total_units };
}

export function orderWriteItem(i: OrderItemPayload): Omit<OrderItemPayload, "order_id"> {
  return { id: i.id, new_item: i.new_item, product_id: i.product_id, treatment_id: i.treatment_id,
    package_type: i.package_type, units: i.units, retail_price_per_unit: i.retail_price_per_unit,
    tote_bulk_discount_per_unit: i.tote_bulk_discount_per_unit, line_subtotal_before_discounts: i.line_subtotal_before_discounts,
    brand_grower_discount_amount: i.brand_grower_discount_amount, tote_bulk_discount_amount: i.tote_bulk_discount_amount,
    line_total_after_discounts_before_early_pay: i.line_total_after_discounts_before_early_pay,
    early_pay_discount_amount: i.early_pay_discount_amount, line_total_after_all_discounts: i.line_total_after_all_discounts,
    break_even_price_per_unit: i.break_even_price_per_unit, profit_per_unit: i.profit_per_unit, total_profit: i.total_profit };
}
