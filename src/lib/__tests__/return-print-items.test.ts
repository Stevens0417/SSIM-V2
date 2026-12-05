import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { beforeAll, describe, expect, it, vi } from "vitest";
import ReturnPrintView from "@/components/print/ReturnPrintView";
import { buildReturnPrintItems } from "../return-print-items";

beforeAll(() => vi.stubGlobal("React", React));

describe("return print labels", () => {
  it("prints packaging absent from pricing with its readable product and treatment names", () => {
    const items = buildReturnPrintItems(
      [{ productId: "packaging-id", treatmentId: "no-treatment-id", packageType: "bag", units: 1 }],
      [], [{ id: "packaging-id", product_name: "Pallet" }], "no-treatment-id"
    );
    const html = renderToStaticMarkup(React.createElement(ReturnPrintView, {
      returnDate: "2026-12-05",
      customer: { name: "Test Customer", farmName: "", tsaNumber: "", phone: "", address: "", city: "", province: "", postalCode: "" },
      items, notes: "Packaging return regression",
    }));
    expect(html).toContain("Pallet");
    expect(html).toContain("NO_TREATMENT");
    expect(html).not.toMatch(/packaging-id|no-treatment-id|seed.?size/i);
    expect(items[0].units).toBe(1);
  });

  it("preserves seed labels, quantities and package types alongside packaging", () => {
    const items = buildReturnPrintItems(
      [
        { productId: "corn", treatmentId: "treated", packageType: "tote", units: 5 },
        { productId: "pallet", treatmentId: "none", packageType: "bag", units: 1 },
      ],
      [{ product_id: "corn", treatment_id: "treated", product_name: "Test Corn", treatment_name: "TREAT" }],
      [{ id: "pallet", product_name: "Pallet" }], "none"
    );
    expect(items).toEqual([
      { product: "Test Corn", treatment: "TREAT", packageType: "tote", units: 5 },
      { product: "Pallet", treatment: "NO_TREATMENT", packageType: "bag", units: 1 },
    ]);
  });
});
