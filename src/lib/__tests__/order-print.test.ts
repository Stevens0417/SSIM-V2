import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { beforeAll, describe, expect, it, vi } from "vitest";
import OrderPrintView, { type PrintItem } from "@/components/print/OrderPrintView";
import { createEmptyItem, recalcLine } from "@/components/orders/OrderItemsTable";
import { buildOrderPrintItems } from "../order-print";
import { saveOrder, updateOrder, type OrderPayload, type OrderItemPayload } from "@/services/order.service";
import { normalizeChu } from "@/services/pricing.service";
import type { PricingOption } from "@/services/pricing.service";

const { rpc } = vi.hoisted(() => ({ rpc: vi.fn(async () => ({ data: { id: "saved-order" }, error: null })) }));
vi.mock("@/lib/supabase/browserClient", () => ({ getSupabaseBrowserClient: () => ({ rpc }) }));
beforeAll(() => vi.stubGlobal("React", React));
const customer = { name: "Synthetic Grower", farmName: "", tsaNumber: "", phone: "", address: "", city: "", province: "", postalCode: "" };
const line: PrintItem = { product: "DKC Test", units: 500, treatment: "FUNGICIDE", packageType: "bag", retailPricePerUnit: 433, finalLineTotal: 179283.65, chu: 3025, seedTrait: "Test Trait", printSeedSize: "AR2" };
function render(items: PrintItem[] = [line]) {
  const element = document.createElement("div");
  element.innerHTML = renderToStaticMarkup(React.createElement(OrderPrintView, { customer, orderDate: "2026-12-05", seasonYear: 2027, notes: "", items, brandGrowerPct: 0, earlyPayPct: 0, totals: { totalUnits: items.reduce((s,i)=>s+i.units,0), subtotalBeforeDiscounts: 216500, brandGrowerDiscountTotal: 37216.35, toteBulkDiscountTotal: 0, subtotalAfterDiscountsBeforeEarlyPay: 179283.65, earlyPayDiscountTotal: 0, totalAfterAllDiscounts: 179283.65 } }));
  return element;
}

describe("customer order print", () => {
  it("prints all ten headers, gross retail, stored net/unit and unchanged program total", () => {
    const root = render(), table = root.querySelector("table")!;
    expect([...table.querySelectorAll("th")].map(x=>x.textContent)).toEqual(["Product","Quantity","CHU","Seed Size","Package Type","Seed Treat.","Seed Trait","Price","Total Price","Price/Unit After All Programs"]);
    expect([...table.querySelector("tbody tr")!.children].map(x=>x.textContent)).toEqual(["DKC Test","500.00","3,025","AR2","Bag","FUNGICIDE","Test Trait","$433.00","$216,500.00","$358.57"]);
    expect(table.querySelector("tbody tr:last-child")!.textContent).toContain("$216,500.00");
    expect(root.textContent).toContain("$179,283.65");
    for (const row of table.querySelectorAll("tr")) expect([...row.children].reduce((s,c)=>s+Number(c.getAttribute("colspan")??1),0)).toBe(10);
    expect(table.querySelector("colgroup")!.children.length).toBe(10);
    expect(table.querySelector("tbody tr:last-child td:last-child")!.textContent).toBe("");
  });
  it("sums gross line amounts and grouped quantities without summing net/unit", () => {
    const root=render([line,{...line,units:1250,finalLineTotal:541250}]);
    const footer=[...root.querySelector("tbody tr:last-child")!.children].map(x=>x.textContent);
    expect(footer).toEqual(["TOTAL","1,750.00","","$757,750.00",""]);
    expect(root.querySelectorAll("tbody tr")[1].textContent).toContain("$433.00");
  });
  it("renders legacy net lineTotal as gross retail × quantity and leaves missing optional fields blank", () => {
    const { chu, seedTrait, printSeedSize, finalLineTotal, ...old }=line;
    const root=render([{...old,lineTotal:179283.65,pricePerUnitAfterPrograms:358.57}]);
    const cells=root.querySelector("tbody tr")!.children;
    for(const i of [2,3,6])expect(cells[i].textContent).toBe("");
    expect(cells[8].textContent).toBe("$216,500.00");
    expect(root.textContent).not.toMatch(/NaN|undefined/);
  });
  it("handles zero units and null metadata safely", () => {
    const root=render([{...line,units:0,chu:null,printSeedSize:"",seedTrait:null,finalLineTotal:0}]);
    expect(root.textContent).not.toMatch(/NaN|Infinity|undefined/);
  });
  it("reads current product metadata without replacing a historical retail price", () => {
    const item={...createEmptyItem(),productId:"p",units:2,retailPricePerUnit:433,lineTotalAfterAllDiscounts:800};
    const pricing: PricingOption[]=[{season_year:2027,product_id:"p",product_name:"Correct product",crop:"corn",chu:3025,seed_trait:"Correct trait",treatment_id:"t",treatment_name:"TREAT",retail_price:999,break_even_price:500}];
    const result=buildOrderPrintItems([item],pricing,[{id:"p",product_name:"Stale catalog",chu:9999,seed_trait:"Stale trait"}])[0];
    expect(result).toMatchObject({product:"Correct product",chu:3025,seedTrait:"Correct trait",retailPricePerUnit:433,retailLineTotal:866,finalLineTotal:800,pricePerUnitAfterPrograms:400});
  });
  it("uses product IDs for metadata and keeps historical retail/net financial values", () => {
    const item={...createEmptyItem(),productId:"old",product:"Historical Soybean",treatment:"Saved Treatment",units:500,retailPricePerUnit:433,lineTotalAfterAllDiscounts:179283.65};
    const result=buildOrderPrintItems([item],[],[{id:"different",product_name:"Wrong",chu:9999,seed_trait:"Wrong"},{id:"old",product_name:"Historical Soybean",chu:3025,seed_trait:"Correct Trait"}])[0];
    expect(result).toMatchObject({product:"Historical Soybean",chu:3025,seedTrait:"Correct Trait",retailPricePerUnit:433,retailLineTotal:216500,finalLineTotal:179283.65});
    expect(result.pricePerUnitAfterPrograms).toBe(179283.65/500);
    expect(normalizeChu("3025")).toBe(3025);
    expect(normalizeChu(null)).toBeNull();
    expect(normalizeChu("invalid")).toBeNull();
  });
});

describe("print-only state versus actual outbound RPC", () => {
  const order: OrderPayload={order_date:"2026-12-05",customer_id:"c",season_year:2027,brand_grower_pct:0,early_pay_pct:0,notes:null,subtotal_before_discounts:216500,brand_grower_discount_total:37216.35,tote_bulk_discount_total:0,subtotal_after_discounts_before_early_pay:179283.65,early_pay_discount_total:0,total_after_all_discounts:179283.65,total_profit:1,avg_profit_per_unit:0.002,total_units:500};
  const item:OrderItemPayload={id:"stable-line",order_id:"o",product_id:"p",treatment_id:"t",package_type:"bag",units:500,retail_price_per_unit:433,tote_bulk_discount_per_unit:0,line_subtotal_before_discounts:216500,brand_grower_discount_amount:37216.35,tote_bulk_discount_amount:0,line_total_after_discounts_before_early_pay:179283.65,early_pay_discount_amount:0,line_total_after_all_discounts:179283.65,break_even_price_per_unit:1,profit_per_unit:1,total_profit:500};
  it.each(["insert","update"])("excludes UI/print metadata from the actual %s payload and fingerprint",async mode=>{
    rpc.mockClear();
    const write=async(size:string)=>{ const rich={...item,printSeedSize:size,seed_trait:"UI only",chu:3025,metadata:{size}};if(mode==="insert")await saveOrder(order,[rich]);else await updateOrder("o",order,[rich]); };
    await write("AR2");await write("AF2");
    const a=rpc.mock.calls[0] as unknown as [string,{p_payload:unknown}],b=rpc.mock.calls[1] as unknown as [string,{p_payload:unknown}];
    expect(a[0]).toBe("ssim_write_v1");expect(a[1].p_payload).toEqual(b[1].p_payload);
    expect(JSON.stringify(a[1].p_payload)).toBe(JSON.stringify(b[1].p_payload));
    expect(JSON.stringify(a[1].p_payload)).not.toMatch(/printSeedSize|seed_size|seed_trait|chu|metadata|AR2|AF2/);
    expect(JSON.stringify(a[1].p_payload)).toContain('"id":"stable-line"');
  });
  it("preserves stored financials/fingerprint and changes only print data when size changes",()=>{
    let row={...createEmptyItem(),units:500,productId:"p",treatmentId:"t",retailPricePerUnit:433};
    row=recalcLine(row,10,8);
    row.storedFinancials={input:{units:row.units,productId:row.productId,treatmentId:row.treatmentId,packageType:row.packageType,retail:row.retailPricePerUnit,breakEven:row.breakEvenPricePerUnit,tote:row.toteBulkDiscountPerUnit,brandPct:10,earlyPct:8},computed:{lineSubtotalBeforeDiscounts:row.lineSubtotalBeforeDiscounts,brandGrowerDiscountAmount:row.brandGrowerDiscountAmount,toteBulkDiscountAmount:row.toteBulkDiscountAmount,lineTotalAfterDiscountsBeforeEarlyPay:row.lineTotalAfterDiscountsBeforeEarlyPay,earlyPayDiscountAmount:row.earlyPayDiscountAmount,lineTotalAfterAllDiscounts:179283.65,profitPerUnit:row.profitPerUnit,totalProfit:row.totalProfit}};
    const a=recalcLine({...row,printSeedSize:"AR2"},10,8),b=recalcLine({...row,printSeedSize:"AF2"},10,8);
    expect(a.storedFinancials).toBe(b.storedFinancials);expect(a.lineTotalAfterAllDiscounts).toBe(179283.65);
    expect({...a,printSeedSize:""}).toEqual({...b,printSeedSize:""});
    expect(buildOrderPrintItems([a],[],[])[0].printSeedSize).toBe("AR2");
    expect(buildOrderPrintItems([b],[],[])[0].printSeedSize).toBe("AF2");
    expect(createEmptyItem().printSeedSize).toBe("");
  });
});
