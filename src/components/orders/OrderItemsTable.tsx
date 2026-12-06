"use client";

import { useMemo } from "react";
import type { PricingOption } from "@/services/pricing.service";
import SearchableSelect, { type SelectOption } from "./SearchableSelect";
import styles from "./OrderItemsTable.module.css";

/* ------------------------------------------------------------------ */
/*  Types                                                              */
/* ------------------------------------------------------------------ */

export interface RowErrors {
  [rowId: string]: {  };
}

export interface OrderItem {
  persisted?: boolean;
  storedFinancials?: {
    input: { units: number; productId: string; treatmentId: string; packageType: string; retail: number; breakEven: number; tote: number; brandPct: number; earlyPct: number };
    computed: Pick<OrderItem, "lineSubtotalBeforeDiscounts" | "brandGrowerDiscountAmount" | "toteBulkDiscountAmount" | "lineTotalAfterDiscountsBeforeEarlyPay" | "earlyPayDiscountAmount" | "lineTotalAfterAllDiscounts" | "profitPerUnit" | "totalProfit">;
  };
  id: string;
  productId: string;
  treatmentId: string;
  product: string;
  treatment: string;
  packageType: "bag" | "tote";
  /** Temporary browser form state, excluded from database DTOs and financial inputs. */
  printSeedSize: string;

  units: number;
  toteBulkDiscountPerUnit: number;
  retailPricePerUnit: number;
  breakEvenPricePerUnit: number;
  // Computed
  lineSubtotalBeforeDiscounts: number;
  brandGrowerDiscountAmount: number;
  toteBulkDiscountAmount: number;
  lineTotalAfterDiscountsBeforeEarlyPay: number;
  earlyPayDiscountAmount: number;
  lineTotalAfterAllDiscounts: number;
  netPricePerUnit: number;
  profitPerUnit: number;
  totalProfit: number;
}

export function createEmptyItem(): OrderItem {
  return {
    id: crypto.randomUUID(),
    productId: "",
    treatmentId: "",
    product: "",
    treatment: "",
    packageType: "bag",
    printSeedSize: "",

    units: 0,
    toteBulkDiscountPerUnit: 0,
    retailPricePerUnit: 0,
    breakEvenPricePerUnit: 0,
    lineSubtotalBeforeDiscounts: 0,
    brandGrowerDiscountAmount: 0,
    toteBulkDiscountAmount: 0,
    lineTotalAfterDiscountsBeforeEarlyPay: 0,
    earlyPayDiscountAmount: 0,
    lineTotalAfterAllDiscounts: 0,
    netPricePerUnit: 0,
    profitPerUnit: 0,
    totalProfit: 0,
  };
}

/* ------------------------------------------------------------------ */
/*  Recalculation helpers (exported for use by parent)                 */
/* ------------------------------------------------------------------ */

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

function safePct(v: number): number {
  const n = Number(v);
  if (!Number.isFinite(n)) return 0;
  return Math.min(100, Math.max(0, n));
}

export function recalcLine(
  item: OrderItem,
  brandGrowerPct: number,
  earlyPayPct: number
): OrderItem {
  const saved = item.storedFinancials;
  if (saved && saved.input.units === item.units && saved.input.productId === item.productId && saved.input.treatmentId === item.treatmentId && saved.input.packageType === item.packageType && saved.input.retail === item.retailPricePerUnit && saved.input.breakEven === item.breakEvenPricePerUnit && saved.input.tote === item.toteBulkDiscountPerUnit && saved.input.brandPct === brandGrowerPct && saved.input.earlyPct === earlyPayPct) {
    return { ...item, ...saved.computed, netPricePerUnit: item.units ? round2(saved.computed.lineTotalAfterAllDiscounts / item.units) : 0 };
  }
  const bgPct = safePct(brandGrowerPct);
  const epPct = safePct(earlyPayPct);
  const lineSubtotalBeforeDiscounts = round2(
    item.units * item.retailPricePerUnit
  );
  const brandGrowerDiscountAmount = round2(
    lineSubtotalBeforeDiscounts * (bgPct / 100)
  );
  const toteBulkDiscountAmount = round2(
    item.units * item.toteBulkDiscountPerUnit
  );
  const lineTotalAfterDiscountsBeforeEarlyPay = round2(
    lineSubtotalBeforeDiscounts -
      brandGrowerDiscountAmount -
      toteBulkDiscountAmount
  );
  const earlyPayDiscountAmount = round2(
    lineTotalAfterDiscountsBeforeEarlyPay * (epPct / 100)
  );
  const lineTotalAfterAllDiscounts = round2(
    lineTotalAfterDiscountsBeforeEarlyPay - earlyPayDiscountAmount
  );
  const netPricePerUnit =
    item.units > 0
      ? round2(lineTotalAfterAllDiscounts / item.units)
      : 0;
  const profitPerUnit =
    item.units > 0
      ? round2(
          lineTotalAfterDiscountsBeforeEarlyPay / item.units -
            item.breakEvenPricePerUnit
        )
      : 0;
  const totalProfit = round2(item.units * profitPerUnit);

  return {
    ...item,
    lineSubtotalBeforeDiscounts,
    brandGrowerDiscountAmount,
    toteBulkDiscountAmount,
    lineTotalAfterDiscountsBeforeEarlyPay,
    earlyPayDiscountAmount,
    lineTotalAfterAllDiscounts,
    netPricePerUnit,
    profitPerUnit,
    totalProfit,
  };
}

export function recalcAllItems(
  items: OrderItem[],
  brandGrowerPct: number,
  earlyPayPct: number
): OrderItem[] {
  return items.map((item) => recalcLine(item, brandGrowerPct, earlyPayPct));
}

/* ------------------------------------------------------------------ */
/*  Helpers                                                            */
/* ------------------------------------------------------------------ */

function fmt(n: number): string {
  return n.toFixed(2);
}

function productSortRank(name: string): number {
  const upper = name.toUpperCase();
  if (upper.startsWith("DKC")) return 0;
  if (upper.startsWith("DKB")) return 1;
  return 2;
}

/* ------------------------------------------------------------------ */
/*  Component                                                          */
/* ------------------------------------------------------------------ */

interface Props {
  items: OrderItem[];
  onChange: (items: OrderItem[]) => void;
  pricingOptions: PricingOption[];
  rowErrors?: RowErrors;
}

export default function OrderItemsTable({
  items,
  onChange,
  pricingOptions,
  rowErrors = {},
}: Props) {
  const productSelectOptions = useMemo<SelectOption[]>(() => {
    const seen = new Map<string, { id: string; name: string }>();
    for (const o of pricingOptions) {
      if (!seen.has(o.product_id)) {
        seen.set(o.product_id, { id: o.product_id, name: o.product_name });
      }
    }
    for (const item of items) {
      if (item.productId && !seen.has(item.productId)) seen.set(item.productId, { id: item.productId, name: item.product || "Unavailable product" });
    }
    return Array.from(seen.values())
      .sort((a, b) => {
        const ra = productSortRank(a.name);
        const rb = productSortRank(b.name);
        if (ra !== rb) return ra - rb;
        return a.name.localeCompare(b.name);
      })
      .map((p) => ({ value: p.id, label: p.name }));
  }, [pricingOptions, items]);

  const treatmentSelectByProduct = useMemo(() => {
    const map = new Map<string, SelectOption[]>();
    for (const o of pricingOptions) {
      if (!map.has(o.product_id)) map.set(o.product_id, []);
      const arr = map.get(o.product_id)!;
      if (!arr.some((t) => t.value === o.treatment_id)) {
        arr.push({ value: o.treatment_id, label: o.treatment_name });
      }
    }
    for (const item of items) {
      if (!item.productId || !item.treatmentId) continue;
      const options = map.get(item.productId) ?? [];
      if (!options.some(option => option.value === item.treatmentId)) options.push({ value: item.treatmentId, label: item.treatment });
      map.set(item.productId, options);
    }
    return map;
  }, [pricingOptions, items]);

  const pricingLookup = useMemo(() => {
    const map = new Map<string, PricingOption>();
    for (const o of pricingOptions) {
      map.set(`${o.product_id}|${o.treatment_id}`, o);
    }
    return map;
  }, [pricingOptions]);

  // Raw patch — parent recalculates all computed fields
  const update = (idx: number, patch: Partial<OrderItem>) => {
    const next = items.map((item, i) =>
      i === idx ? { ...item, ...patch } : item
    );
    onChange(next);
  };

  const handleProductChange = (idx: number, productId: string) => {
    const opt = pricingOptions.find((o) => o.product_id === productId);
    update(idx, {
      productId,
      printSeedSize: items[idx].productId === productId ? items[idx].printSeedSize : "",
      product: opt?.product_name ?? "",
      treatmentId: "",
      treatment: "",
      retailPricePerUnit: 0,
      breakEvenPricePerUnit: 0,

    });
  };

  const handleTreatmentChange = (
    idx: number,
    treatmentId: string,
    productId: string
  ) => {
    const po = pricingLookup.get(`${productId}|${treatmentId}`);
    const tOpt = treatmentSelectByProduct
      .get(productId)
      ?.find((t) => t.value === treatmentId);
    update(idx, {
      treatmentId,
      treatment: tOpt?.label ?? "",
      retailPricePerUnit: po?.retail_price ?? 0,
      breakEvenPricePerUnit: po?.break_even_price ?? 0,
    });
  };

  const addRow = () => onChange([...items, createEmptyItem()]);

  const removeRow = (idx: number) => {
    if (items.length <= 1) return;
    onChange(items.filter((_, i) => i !== idx));
  };

  const disabled = pricingOptions.length === 0;

  return (
    <>
      <p id="order-print-size-help" className={styles.help}>Seed size is for printing only and is not saved.</p>
      <div className={styles.wrapper}>
        <table className={styles.table}>
          <colgroup>
            <col style={{ width: 150 }} />
            <col style={{ width: 120 }} />
            <col style={{ width: 52 }} />
            <col style={{ width: 90 }} />
            <col style={{ width: 80 }} />
            <col style={{ width: 72 }} />
            <col style={{ width: 72 }} />
            <col style={{ width: 72 }} />
            <col style={{ width: 72 }} />
            <col style={{ width: 82 }} />
            <col style={{ width: 26 }} />
          </colgroup>
          <thead>
            <tr>
              <th className={styles.colProduct}>Product</th>
              <th className={styles.colTreatment}>Treatment</th>
              <th className={styles.colPkg}>Pkg</th>
              <th className={styles.colSize}>Seed Size</th>
              <th className={styles.colNum}>Units</th>
              <th className={styles.colMoney}>Retail $/U</th>
              <th className={styles.colMoney}>Net $/U</th>
              <th className={styles.colMoney}>BE $/U</th>
              <th className={styles.colMoney}>Profit $/U</th>
              <th className={styles.colTotal}>Line Total</th>
              <th className={styles.colAction} />
            </tr>
          </thead>
          <tbody>
            {items.map((item, i) => {
              const treatmentOpts =
                treatmentSelectByProduct.get(item.productId) ?? [];
              return (
                <tr key={item.id}>
                  <td>
                    <SearchableSelect
                      options={productSelectOptions}
                      value={item.productId}
                      onChange={(val) => handleProductChange(i, val)}
                      placeholder="Product…"
                      disabled={disabled}
                    />
                  </td>
                  <td>
                    <SearchableSelect
                      options={treatmentOpts}
                      value={item.treatmentId}
                      onChange={(val) =>
                        handleTreatmentChange(i, val, item.productId)
                      }
                      placeholder="Treatment…"
                      disabled={disabled || !item.productId}
                    />
                  </td>
                  <td>
                    <select
                      className={styles.pkgSelect}
                      value={item.packageType}
                      onChange={(e) =>
                        update(i, {
                          packageType: e.target.value as "bag" | "tote",
                        })
                      }
                    >
                      <option value="bag">Bag</option>
                      <option value="tote">Seedpak</option>
                    </select>
                  </td>

                  <td>
                    <label className={styles.srOnly} htmlFor={`print-size-${item.id}`}>Seed Size, line {i + 1}</label>
                    <input id={`print-size-${item.id}`} className={styles.sizeInput} value={item.printSeedSize}
                      aria-describedby="order-print-size-help" onChange={e => update(i, { printSeedSize: e.target.value })} />
                  </td>
                  <td>
                    <input
                      className={styles.numInput}
                      type="number"
                      min={0}
                      step={1}
                      value={item.units || ""}
                      placeholder="0"
                      onChange={(e) =>
                        update(i, {
                          units: Math.max(0, Number(e.target.value) || 0),
                        })
                      }
                    />
                  </td>
                  <td>
                    <span className={styles.moneyCell}>
                      ${fmt(item.retailPricePerUnit)}
                    </span>
                  </td>
                  <td>
                    <span className={styles.moneyCell}>
                      ${fmt(item.netPricePerUnit)}
                    </span>
                  </td>
                  <td>
                    <span className={styles.moneyCell}>
                      ${fmt(item.breakEvenPricePerUnit)}
                    </span>
                  </td>
                  <td>
                    <span
                      className={`${styles.moneyCell} ${
                        item.profitPerUnit > 0
                          ? styles.positive
                          : item.profitPerUnit < 0
                          ? styles.negative
                          : ""
                      }`}
                    >
                      ${fmt(item.profitPerUnit)}
                    </span>
                  </td>
                  <td>
                    <span className={styles.moneyCell}>
                      ${fmt(item.lineTotalAfterAllDiscounts)}
                    </span>
                  </td>
                  <td>
                    <button
                      className={styles.removeBtn}
                      onClick={() => removeRow(i)}
                      disabled={items.length <= 1}
                      title="Remove row"
                    >
                      ×
                    </button>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      <div className={styles.mobileCards}>
        {items.map((item, i) => <div key={item.id} className={styles.card}>
          <label>Product<SearchableSelect options={productSelectOptions} value={item.productId} onChange={v => handleProductChange(i, v)} placeholder="Product…" disabled={disabled} /></label>
          <label>Treatment<SearchableSelect options={treatmentSelectByProduct.get(item.productId) ?? []} value={item.treatmentId} onChange={v => handleTreatmentChange(i, v, item.productId)} placeholder="Treatment…" disabled={disabled || !item.productId} /></label>
          <label htmlFor={`mobile-size-${item.id}`}>Seed Size</label>
          <input id={`mobile-size-${item.id}`} className={styles.input} value={item.printSeedSize} aria-describedby="order-print-size-help" onChange={e => update(i, { printSeedSize: e.target.value })} />
          <label>Package Type<select className={styles.pkgSelect} value={item.packageType} onChange={e => update(i, { packageType: e.target.value as "bag" | "tote" })}><option value="bag">Bag</option><option value="tote">Seedpak</option></select></label>
          <label>Units<input className={styles.numInput} type="number" min={0} step={1} value={item.units || ""} onChange={e => update(i, { units: Math.max(0, Number(e.target.value) || 0) })} /></label>
          <div>Retail $/U: ${fmt(item.retailPricePerUnit)} · Net $/U: ${fmt(item.netPricePerUnit)}</div>
          <div>BE $/U: ${fmt(item.breakEvenPricePerUnit)} · Profit $/U: ${fmt(item.profitPerUnit)}</div>
          <div>Line Total: ${fmt(item.lineTotalAfterAllDiscounts)}</div>
          <button className={styles.removeBtn} disabled={items.length <= 1} onClick={() => removeRow(i)} title="Remove row">Remove line {i + 1}</button>
        </div>)}
      </div>

      <button className={styles.addBtn} onClick={addRow}>
        + Add Row
      </button>
    </>
  );
}
