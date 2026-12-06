import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { beforeAll, describe, expect, it, vi } from "vitest";
import type { SupabaseClient } from "@supabase/supabase-js";
import { WRITE_CONTRACT, writeTransaction } from "../transactions";
import { makeSaveConfirmedDeliveryTool } from "../agent/tools/save-confirmed-delivery";
import { makeSaveConfirmedReturnTool } from "../agent/tools/save-confirmed-return";
import { makeSaveConfirmedReplantTool } from "../agent/tools/save-confirmed-replant";
import { makeSaveConfirmedStagedDeliveryTool } from "../agent/tools/save-confirmed-staged-delivery";
import { validateApprovedQuery } from "../agent/sql/validate-approved-query";
import DeliveryItemsTable, { createEmptyDeliveryItem } from "@/components/deliveries/DeliveryItemsTable";
import ReturnItemsTable, { createEmptyReturnItem } from "@/components/returns/ReturnItemsTable";
import ReplantItemsTable, { createEmptyReplantItem } from "@/components/replants/ReplantItemsTable";
import ShipmentItemsTable, { createEmptyShipmentItem } from "@/components/bayer-shipments/ShipmentItemsTable";
import OrderItemsTable, { createEmptyItem, recalcLine } from "@/components/orders/OrderItemsTable";
import DeliveryPrintView from "@/components/print/DeliveryPrintView";
import ReturnPrintView from "@/components/print/ReturnPrintView";
import ReplantPrintView from "@/components/print/ReplantPrintView";
import StagedDeliveryPrintView from "@/components/print/StagedDeliveryPrintView";
import BayerShipmentPrintView from "@/components/print/BayerShipmentPrintView";
import OrderPrintView from "@/components/print/OrderPrintView";
import InventoryPrintView from "@/components/print/InventoryPrintView";
import StagedDeliveryChecklistView from "@/components/print/StagedDeliveryChecklistView";

beforeAll(() => vi.stubGlobal("React", React));

const pricing = [{ product_id: "p", product_name: "Synthetic Corn", treatment_id: "t", treatment_name: "TREAT", crop: "corn" }];
const customer = { name: "Synthetic Customer", farmName: "", tsaNumber: "", phone: "", address: "", city: "", province: "", postalCode: "" };
const item = { product: "Synthetic Corn", treatment: "TREAT", units: 17, packageType: "tote", seedSize: "LEGACY_VALUE" };

function checkTableShape(html: string) {
  const root = document.createElement("div");
  root.innerHTML = html;
  for (const table of root.querySelectorAll("table")) {
    const expected = table.querySelector("thead tr")?.children.length;
    if (!expected) continue;
    for (const row of table.querySelectorAll("tbody tr, tfoot tr")) {
      const count = [...row.children].reduce((sum, cell) => sum + Number(cell.getAttribute("colspan") ?? 1), 0);
      expect(count, row.outerHTML).toBe(expected);
    }
  }
}

describe("size-free manual entry and print contracts", () => {
  for (const [name, component, factory] of [
    ["order", OrderItemsTable, createEmptyItem],
    ["delivery", DeliveryItemsTable, createEmptyDeliveryItem],
    ["return", ReturnItemsTable, createEmptyReturnItem],
    ["replant", ReplantItemsTable, createEmptyReplantItem],
    ["receipt", ShipmentItemsTable, createEmptyShipmentItem],
  ] as const) {
    it(`${name} corn form retains its ${name === "order" ? "optional print-only size" : "size-free"} entry contract`, () => {
      const row = { ...factory(), productId: "p", treatmentId: "t", product: "Synthetic Corn", treatment: "TREAT", units: 17 };
      const html = renderToStaticMarkup(React.createElement(component as React.ComponentType<any>, { items: [row], onChange: vi.fn(), pricingOptions: pricing, packagingProducts: [], noTreatmentId: null }));
      if (name === "order") expect(html).toContain("Seed size is for printing only and is not saved.");
      else expect(html).not.toMatch(/seed.?size/i);
      expect(html).not.toMatch(/value="(?:AR|AR2|AF|AF2|P26)"/i);
      expect(html).toContain("Synthetic Corn");
      expect(html).toContain("Seedpak");
      checkTableShape(html);
    });
  }
  for (const [name, component, props] of [
    ["delivery", DeliveryPrintView, { deliveryDate: "2026-12-01", customer, items: [item], notes: "" }],
    ["return", ReturnPrintView, { returnDate: "2026-12-01", customer, items: [item], notes: "" }],
    ["replant", ReplantPrintView, { replantDate: "2026-12-01", customer, items: [item], notes: "" }],
    ["staging", StagedDeliveryPrintView, { deliveryDate: "2026-12-01", customer, items: [item], notes: "" }],
    ["receipt", BayerShipmentPrintView, { shipmentDate: "2026-12-01", shipmentNumber: "TEST", seasonYear: 2027, items: [item] }],
    ["order", OrderPrintView, { orderDate: "2026-12-01", seasonYear: 2027, customer, notes: "", items: [{ ...item, retailPricePerUnit: 100, pricePerUnitAfterPrograms: 95, lineTotal: 1615 }], brandGrowerPct: 0, earlyPayPct: 5, totals: { totalUnits: 17, subtotalBeforeDiscounts: 1700, brandGrowerDiscountTotal: 0, toteBulkDiscountTotal: 0, subtotalAfterDiscountsBeforeEarlyPay: 1700, earlyPayDiscountTotal: 85, totalAfterAllDiscounts: 1615 } }],
    ["inventory", InventoryPrintView, { printDate: "2026-12-01", rows: [{ product_id: "p", treatment_id: "t", product_name: "Synthetic Corn", treatment_name: "TREAT", crop: "corn", package_type: "tote", units_on_hand: 117, units_staged: 17, available_units: 100, seed_size: "LEGACY_VALUE" }] }],
    ["checklist", StagedDeliveryChecklistView, { data: { printDate: "2026-12-01", seasonYear: 2027, totalDeliveries: 1, totalUnits: 17, rows: [{ customerId: "c", customerName: "Synthetic Customer", farmName: "", stagedDeliveryId: "s", stagedDate: "2026-12-01", product: item.product, treatment: item.treatment, packageType: "tote", unitsStaged: 17, notes: "", seedSize: "LEGACY_VALUE" }] } }],
  ] as const) {
    it(`${name} printing tolerates legacy JSON, ignores archived sizes, and preserves aligned columns`, () => {
      const html = renderToStaticMarkup(React.createElement(component as React.ComponentType<any>, props));
      expect(html).not.toMatch(/LEGACY_VALUE/i);
      if (name !== "order") expect(html).not.toMatch(/seed.?size/i);
      expect(html).toContain("Synthetic Corn");
      expect(html).toContain("17");
      checkTableShape(html);
    });
  }
  it("retains historical financial values for unchanged input facts", () => {
    const row = { ...createEmptyItem(), productId: "p", treatmentId: "t", units: 3, retailPricePerUnit: 100, breakEvenPricePerUnit: 40 };
    row.storedFinancials = {
      input: { units: 3, productId: "p", treatmentId: "t", packageType: "bag", retail: 100, breakEven: 40, tote: 0, brandPct: 0, earlyPct: 0 },
      computed: { lineSubtotalBeforeDiscounts: 300, brandGrowerDiscountAmount: 0, toteBulkDiscountAmount: 0, lineTotalAfterDiscountsBeforeEarlyPay: 300, earlyPayDiscountAmount: 0, lineTotalAfterAllDiscounts: 299.97, profitPerUnit: 59.99, totalProfit: 179.97 },
    };
    expect(recalcLine(row, 0, 0).totalProfit).toBe(179.97);
    expect(recalcLine({ ...row, units: 4 }, 0, 0).totalProfit).toBe(240);
  });
});

function clients(draft: Record<string, unknown>) {
  const chain: Record<string, any> = {};
  for (const method of ["select", "eq", "contains", "order", "limit"]) chain[method] = vi.fn(() => chain);
  chain.single = vi.fn(async () => ({ data: { output_json: draft, input_json: {} }, error: null }));
  chain.then = (resolve: (value: unknown) => void) => resolve({ data: [], error: null });
  const rpc = vi.fn(async () => ({ data: { id: "staged", ids: ["allocation-1", "allocation-2"], unmatched_lines: 0 }, error: null }));
  return {
    user: { from: vi.fn(() => chain), rpc } as unknown as SupabaseClient,
    service: { from: vi.fn(() => ({ ...chain, insert: vi.fn(async () => ({ error: null })) })) } as unknown as SupabaseClient,
    rpc,
  };
}
function draftFor(kind: string) {
  const date = kind === "staged_delivery" ? "staged_date" : `${kind}_date`;
  const qty = kind === "staged_delivery" ? "units_staged" : kind === "delivery" ? "units_delivered" : kind === "return" ? "units_returned" : "units_replanted";
  return { contract_version: WRITE_CONTRACT, draft_type: kind, ready_for_confirmation: true, customer: { resolved_customer_id: "c", status: "resolved" }, [date]: { resolved_date: "2026-12-01", status: "resolved" }, season_year: { resolved_season_year: 2027, status: "resolved" }, items: [{ product: { resolved_product_id: "p", status: "resolved" }, treatment: { resolved_treatment_id: "t", status: "resolved" }, package_type: { resolved_package_type: "Seedpak", status: "resolved" }, [qty]: { resolved_units: 70, status: "resolved" } }] };
}
for (const [kind, factory] of [["delivery", makeSaveConfirmedDeliveryTool], ["return", makeSaveConfirmedReturnTool], ["replant", makeSaveConfirmedReplantTool], ["staged_delivery", makeSaveConfirmedStagedDeliveryTool]] as const) {
  describe(`${kind} chat confirmation`, () => {
    it("requires confirmation and never writes from an unconfirmed request", async () => {
      const c = clients(draftFor(kind));
      const tool = factory(c.user, c.service, "user", "thread", "show me the draft");
      const result = await tool.execute!({ draft_id: "draft", confirmation_text: "show me the draft" }, {} as any);
      expect(result).toMatchObject({ success: false, not_confirmed: true });
      expect(c.rpc).not.toHaveBeenCalled();
    });
    it("rejects a legacy pending draft without dereferencing obsolete fields", async () => {
      const draft = draftFor(kind);
      const legacy = { ...draft, contract_version: undefined };
      const c = clients(legacy);
      const tool = factory(c.user, c.service, "user", "thread", "yes");
      const result = await tool.execute!({ draft_id: "draft", confirmation_text: "yes" }, {} as any);
      expect(result).toMatchObject({ success: false, tool_error: true });
      expect(c.rpc).not.toHaveBeenCalled();
    });
    it("saves a confirmed size-free draft through the shared atomic policy", async () => {
      const c = clients(draftFor(kind));
      const tool = factory(c.user, c.service, "user", "thread", "yes");
      const result = await tool.execute!({ draft_id: "draft", confirmation_text: "yes" }, {} as any);
      expect(result).toMatchObject({ success: true });
      expect(c.rpc).toHaveBeenCalledTimes(1);
      const payload = c.rpc.mock.calls[0] as unknown as [string, Record<string, unknown>];
      expect(payload[0]).toBe("ssim_write_v1");
      expect(payload[1].p_request_id).toBe("draft");
      expect(JSON.stringify(payload)).not.toMatch(/seed.?size/i);
    });
  });
}

it("retries an uncertain transport response with the identical request ID", async () => {
  const rpc = vi.fn().mockRejectedValueOnce(new TypeError("connection lost")).mockResolvedValueOnce({ data: { ids: ["committed"] }, error: null });
  const result = await writeTransaction({ rpc } as unknown as SupabaseClient, "movement", { lines: [] }, "request-1");
  expect(result.ids).toEqual(["committed"]);
  expect(rpc.mock.calls[0]).toEqual(rpc.mock.calls[1]);
});
it("does not expose new writes through the SQL fallback", () => {
  expect(validateApprovedQuery("select ssim_write_v1('movement', '{}'::jsonb, gen_random_uuid()) from v_agent_inventory limit 1").valid).toBe(false);
  expect(validateApprovedQuery("select set_config('ssim.write_contract','size-free-v1',true) from v_agent_inventory limit 1").valid).toBe(false);
  expect(validateApprovedQuery("select sum(available_units) from v_agent_inventory limit 1").valid).toBe(true);
});

it("resolves corn drafts without an obsolete required field or lookup", async () => {
  const factories = [
    (await import("../agent/tools/draft-delivery-from-chat")).makeDraftDeliveryFromChatTool,
    (await import("../agent/tools/draft-return-from-chat")).makeDraftReturnFromChatTool,
    (await import("../agent/tools/draft-replant-from-chat")).makeDraftReplantFromChatTool,
    (await import("../agent/tools/draft-staged-delivery-from-chat")).makeDraftStagedDeliveryFromChatTool,
  ];
  const queries: string[] = [];
  const from = (table: string) => {
    const chain: Record<string, any> = {};
    const rows = table === "customers" ? [{ id: "c", customer_name: "Synthetic Customer", farm_name: null }]
      : table === "v_pricing_options" ? pricing
      : table === "v_on_hand_inventory" ? [{ available_units: 100 }]
      : [{ season_year: 2027 }];
    for (const method of ["eq", "ilike", "or", "limit", "order", "insert"]) chain[method] = () => chain;
    chain.select = (columns: string) => { queries.push(columns); return chain; };
    chain.single = async () => ({ data: { id: "draft" }, error: null });
    chain.then = (resolve: (value: unknown) => void) => resolve({ data: rows, error: null });
    return chain;
  };
  const client = { from } as unknown as SupabaseClient;
  for (const factory of factories) {
    const tool = factory(client, client, "user", "thread", "2027 on 2026-12-01");
    expect(JSON.stringify(tool.inputSchema)).not.toMatch(/seed.?size/i);
    const result = await (tool.execute as any)({ customerName: "Synthetic Customer", seasonYear: 2027, deliveryDate: "2026-12-01", returnDate: "2026-12-01", replantDate: "2026-12-01", stagedDate: "2026-12-01", items: [{ productName: "Synthetic Corn", treatmentName: "TREAT", units: 17, packageType: "Seedpak" }] }, {});
    expect(result).toMatchObject({ ready_for_confirmation: true, contract_version: WRITE_CONTRACT, missing_fields: [] });
    expect(JSON.stringify(result)).not.toMatch(/seed.?size/i);
  }
  expect(queries.join(",")).not.toMatch(/seed.?size/i);
});

it("rejects duplicate receipt keys before saving and preserves signed/net-zero units", async () => {
  const { validateReceiptItems } = await import("@/services/bayer-shipment.service");
  const line = { product_id: "p", treatment_id: "t", package_type: "bag", units_received: -20 };
  expect(() => validateReceiptItems([line, { ...line, units_received: 120 }])).toThrow(/Duplicate receipt/);
  expect(() => validateReceiptItems([{ ...line, units_received: 0 }, { ...line, package_type: "tote" }])).not.toThrow();
});

it("keeps fulfillment groups separate by customer/product/treatment IDs despite matching labels", async () => {
  const { aggregateRows } = await import("../agent/tools/get-customer-order-fulfillment-status");
  const base = { customer_id: "c1", customer_name: "Same Customer", farm_name: null, season_year: 2027, product_id: "p1", product_name: "Same Product", treatment_id: "t1", treatment_name: "Same Treatment", package_type: "bag", ordered_units: 30, delivered_units: 0, returned_units: 0, replanted_units: 0 };
  const result = aggregateRows([base, { ...base, customer_id: "c2" }, { ...base, product_id: "p2" }, { ...base, treatment_id: "t2" }], false);
  expect(result.rows).toHaveLength(4);
  expect(result.rows.every(row => row.units_ordered === 30)).toBe(true);
});

it("requires a current conversion preparation before accepting a chat confirmation", async () => {
  const { makeConvertConfirmedStagedDeliveryTool } = await import("../agent/tools/convert-confirmed-staged-delivery");
  const c = clients({});
  const tool = makeConvertConfirmedStagedDeliveryTool(c.user, c.service, "user", "thread", "yes");
  const result = await tool.execute!({ staged_delivery_id: "staged", confirmation_text: "yes" }, {} as any);
  expect(result).toMatchObject({ success: false, tool_error: true });
  expect(c.rpc).not.toHaveBeenCalled();
});

it("marks refreshed conversion summaries and their stored consent record with the current contract", async () => {
  const { makePrepareStagedDeliveryConversionTool } = await import("../agent/tools/prepare-staged-delivery-conversion");
  const row = { staged_delivery_id: "staged", staged_date: "2026-12-01", customer_name: "Synthetic Customer", farm_name: null, notes: null, product_name: "Synthetic Corn", treatment_name: "TREAT", package_type: "bag", units_staged: 17, status: "in_progress" };
  const chain: Record<string, any> = {};
  for (const method of ["select", "eq", "limit"]) chain[method] = () => chain;
  chain.then = (resolve: (value: unknown) => void) => resolve({ data: [row], error: null });
  const insert = vi.fn(async () => ({ error: null }));
  const user = { from: () => chain } as unknown as SupabaseClient;
  const service = { from: () => ({ insert }) } as unknown as SupabaseClient;
  const tool = makePrepareStagedDeliveryConversionTool(user, service, "user", "thread", "convert staged");
  const result = await tool.execute!({ stagedDeliveryId: "staged" }, {} as any);
  expect(result).toMatchObject({ status: "ready_for_confirmation", contract_version: WRITE_CONTRACT });
  expect((insert.mock.calls[0] as unknown as [Record<string, any>])[0].output_json.contract_version).toBe(WRITE_CONTRACT);
});

it("converts a freshly prepared confirmed chat request through the same idempotent database operation", async () => {
  const { makeConvertConfirmedStagedDeliveryTool } = await import("../agent/tools/convert-confirmed-staged-delivery");
  const c = clients({});
  const user = { rpc: c.rpc, from: (table: string) => {
    const chain: Record<string, any> = {};
    for (const method of ["select", "eq", "contains", "order", "limit"]) chain[method] = () => chain;
    chain.then = (resolve: (value: unknown) => void) => resolve({ data: table === "agent_tool_calls" ? [{ output_json: { contract_version: WRITE_CONTRACT } }] : [{ staged_delivery_id: "staged", customer_id: "c", customer_name: "Synthetic Customer", season_year: 2027, staged_date: "2026-12-01", status: "in_progress" }], error: null });
    return chain;
  } } as unknown as SupabaseClient;
  const tool = makeConvertConfirmedStagedDeliveryTool(user, c.service, "user", "thread", "yes");
  const result = await tool.execute!({ staged_delivery_id: "staged", confirmation_text: "yes" }, {} as any);
  expect(result).toMatchObject({ success: true, delivery_ids: ["allocation-1", "allocation-2"] });
  expect((c.rpc.mock.calls[0] as unknown as [string, Record<string, any>])[1]).toMatchObject({ p_operation: "convert", p_payload: { id: "staged" } });
});
