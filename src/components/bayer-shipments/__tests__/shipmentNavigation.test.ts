import React, { useState } from "react";
import { createRoot, type Root } from "react-dom/client";
import { act } from "react-dom/test-utils";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import ShipmentItemsTable, { createEmptyShipmentItem, type ShipmentItem } from "../ShipmentItemsTable";
import type { PricingOption } from "@/services/pricing.service";

const pricing: PricingOption[] = ["One", "Two"].map((name, i) => ({
  season_year: 2026, product_id: "seed", product_name: "Synthetic seed", crop: "corn",
  chu: null, seed_trait: null, treatment_id: `t${i}`, treatment_name: name,
  retail_price: 100, break_even_price: 80,
}));
const seedRow = (): ShipmentItem => ({ ...createEmptyShipmentItem(), productId: "seed", product: "Synthetic seed", treatmentId: "t0", treatment: "One", units: -12, packageType: "tote" });
let root: Root, container: HTMLDivElement, mobile: boolean;
let latest: ShipmentItem[];
let scroll: ReturnType<typeof vi.fn>;

function Harness({ initial, disabled = false }: { initial: ShipmentItem[]; disabled?: boolean }) {
  const [items, setItems] = useState(initial);
  latest = items;
  return React.createElement(ShipmentItemsTable, {
    items, onChange: setItems, pricingOptions: pricing,
    packagingProducts: [{ id: "pallet", product_name: "PALLET" }],
    noTreatmentId: "none", disabled,
  });
}
async function render(initial: ShipmentItem[], disabled = false) {
  await act(async () => root.render(React.createElement(Harness, { initial, disabled })));
}
function rows() {
  return Array.from(container.querySelectorAll<HTMLElement>(mobile ? '[data-shipment-row]:not(tr)' : 'tr[data-shipment-row]'));
}
function inputs(row: HTMLElement) { return Array.from(row.querySelectorAll<HTMLInputElement | HTMLSelectElement>("input, select")); }
async function focus(element: HTMLElement) { await act(async () => element.focus()); }
async function key(element: HTMLElement, key: string, shiftKey = false) {
  const event = new KeyboardEvent("keydown", { key, shiftKey, bubbles: true, cancelable: true });
  await act(async () => element.dispatchEvent(event));
  return event;
}

beforeEach(() => {
  mobile = false;
  vi.stubGlobal("IS_REACT_ACT_ENVIRONMENT", true);
  // jsdom has no layout; model only which responsive layout is visible.
  vi.spyOn(HTMLElement.prototype, "getClientRects").mockImplementation(function (this: HTMLElement) {
    const card = !!this.closest('[class*="cardList"]');
    const desktop = !!this.closest('[class*="wrapper"]');
    return ((card && !mobile) || (desktop && mobile) ? [] : [new DOMRect()]) as unknown as DOMRectList;
  });
  scroll = vi.fn();
  Object.defineProperty(HTMLElement.prototype, "scrollIntoView", { configurable: true, value: scroll });
  container = document.createElement("div"); document.body.append(container); root = createRoot(container);
});
afterEach(async () => {
  await act(async () => root.unmount()); container.remove();
  delete (HTMLElement.prototype as Partial<HTMLElement>).scrollIntoView;
  vi.restoreAllMocks(); vi.unstubAllGlobals();
});

describe.each([false, true])("shipment cell navigation (mobile=%s)", (isMobile) => {
  beforeEach(() => { mobile = isMobile; });

  it("keeps focus after keyboard selection, closes the old menu on Tab, and navigates editable cells in both directions", async () => {
    await render([seedRow(), seedRow()]);
    const [product, treatment, units, pkg] = inputs(rows()[0]);
    await focus(product);
    await key(product, "Enter");
    expect(document.activeElement).toBe(product);
    expect(await key(product, "Tab")).toHaveProperty("defaultPrevented", true);
    expect(document.activeElement).toBe(treatment);
    await key(treatment, "ArrowDown"); await key(treatment, "Enter");
    expect(latest[0].treatmentId).toBe("t1");
    expect(document.activeElement).toBe(treatment);
    await key(treatment, "Tab"); expect(document.activeElement).toBe(units);
    expect(document.querySelector('[class*="dropdown"]')).toBeNull();
    await key(units, "Tab"); expect(document.activeElement).toBe(pkg);
    await key(pkg, "Tab"); expect(document.activeElement).toBe(inputs(rows()[1])[0]);
    await key(inputs(rows()[1])[0], "Tab", true); expect(document.activeElement).toBe(pkg);
    await key(pkg, "Tab", true); expect(document.activeElement).toBe(units);
    expect((await key(product, "Tab", true)).defaultPrevented).toBe(false);
    expect((await key(inputs(rows()[1])[3], "Tab")).defaultPrevented).toBe(false);
  });

  it("skips disabled or absent treatments and ignores row actions", async () => {
    await render([createEmptyShipmentItem(), { ...seedRow(), productId: "pallet" }]);
    const [product, , units, pkg] = inputs(rows()[0]);
    await focus(product); await key(product, "Tab"); expect(document.activeElement).toBe(units);
    await key(units, "Tab"); await key(pkg, "Tab");
    const packagingInputs = inputs(rows()[1]);
    expect(document.activeElement).toBe(packagingInputs[0]);
    await key(packagingInputs[0], "Tab"); expect(document.activeElement).toBe(packagingInputs[1]);
    const remove = rows()[0].querySelector("button")!;
    expect((await key(remove, "Tab")).defaultPrevented).toBe(false);
  });

  it("reveals and focuses only the newly added visible row, preserving prior IDs and values", async () => {
    const initial = Array.from({ length: 35 }, seedRow);
    await render(initial);
    expect(scroll).not.toHaveBeenCalled();
    const add = Array.from(container.querySelectorAll("button")).find(b => b.textContent === "+ Add Row")!;
    await act(async () => add.click());
    expect(latest.slice(0, 35)).toEqual(initial);
    expect(latest).toHaveLength(36);
    expect(document.activeElement).toBe(rows()[35]);
    expect(scroll).toHaveBeenCalledTimes(1);
    expect(scroll.mock.instances[0]).toBe(rows()[35]);
    expect(scroll).toHaveBeenCalledWith({ block: "nearest", inline: "nearest" });
    await key(rows()[35], "Tab");
    expect(document.activeElement).toBe(inputs(rows()[35])[0]);
    await render(initial, true);
    expect(inputs(rows()[35]).every(cell => cell.disabled)).toBe(true);
    expect(scroll).toHaveBeenCalledTimes(1);
  });
});

it("scrolls the dropdown list rather than any page ancestor", async () => {
  await render([seedRow()]);
  const product = inputs(rows()[0])[0]; await focus(product);
  const list = document.querySelector<HTMLElement>('[class*="dropdown"]')!;
  Object.defineProperty(list, "clientHeight", { value: 20 });
  Object.defineProperties(list.children[1], { offsetTop: { value: 50 }, offsetHeight: { value: 15 } });
  await key(product, "ArrowDown");
  expect(list.scrollTop).toBe(45);
  expect(scroll).not.toHaveBeenCalled();
});
