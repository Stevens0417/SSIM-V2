"use client";

import { useLayoutEffect, useMemo, useRef, type KeyboardEvent } from "react";
import type { PricingOption } from "@/services/pricing.service";
import type { PackagingProduct } from "@/services/bayer-shipment.service";
import SearchableSelect, { type SelectOption } from "../orders/SearchableSelect";
import styles from "./ShipmentItemsTable.module.css";

export interface ShipmentItem {
  persisted?: boolean;
  id: string;
  productId: string;
  treatmentId: string;
  product: string;
  treatment: string;
  units: number;

  packageType: "bag" | "tote";
}

export interface RowErrors {
  [rowId: string]: {
    product?: boolean;
    treatment?: boolean;
    units?: boolean;

  };
}

export function createEmptyShipmentItem(): ShipmentItem {
  return {
    id: crypto.randomUUID(),
    productId: "",
    treatmentId: "",
    product: "",
    treatment: "",
    units: 0,

    packageType: "bag",
  };
}

function productSortRank(name: string): number {
  const upper = name.toUpperCase();
  if (upper.startsWith("DKC")) return 0;
  if (upper.startsWith("DKB")) return 1;
  if (upper === "PALLET" || upper === "SEEDPAK") return 3;
  return 2;
}

interface Props {
  items: ShipmentItem[];
  onChange: (items: ShipmentItem[]) => void;
  pricingOptions: PricingOption[];
  packagingProducts: PackagingProduct[];
  noTreatmentId: string | null;
  rowErrors?: RowErrors;
  disabled?: boolean;
}

export default function ShipmentItemsTable({
  items,
  onChange,
  pricingOptions,
  packagingProducts,
  noTreatmentId,
  rowErrors = {},
  disabled = false,
}: Props) {
  const desktopRef = useRef<HTMLDivElement>(null);
  const mobileRef = useRef<HTMLDivElement>(null);
  const addedRowId = useRef<string | null>(null);

  useLayoutEffect(() => {
    if (!addedRowId.current) return;
    // Both responsive layouts are mounted; focus only the visible new row.
    const row = [desktopRef.current, mobileRef.current]
      .flatMap((layout) => Array.from(layout?.querySelectorAll<HTMLElement>("[data-shipment-row]") ?? []))
      .find((element) => element.dataset.shipmentRow === addedRowId.current && element.getClientRects().length > 0);
    if (!row) return;
    addedRowId.current = null;
    // Focus the row itself so the next Tab enters its first cell without
    // immediately opening a dropdown over the Add Row button.
    row.focus({ preventScroll: true });
    row.scrollIntoView({ block: "nearest", inline: "nearest" });
  }, [items]);

  const handleCellTab = (event: KeyboardEvent<HTMLDivElement>) => {
    if (event.key !== "Tab" || event.altKey || event.ctrlKey || event.metaKey) return;
    const cells = Array.from(event.currentTarget.querySelectorAll<HTMLElement>(
      'input:not([type="hidden"]), select, textarea, [contenteditable="true"]'
    )).filter((cell) => !cell.matches(":disabled, [readonly]") && cell.tabIndex >= 0 && cell.getClientRects().length > 0);
    const target = event.target as HTMLElement;
    const index = cells.indexOf(target);
    let next: HTMLElement | undefined;
    if (index >= 0) {
      next = cells[index + (event.shiftKey ? -1 : 1)];
    } else if (target.hasAttribute("data-shipment-row")) {
      // Mobile cards have a remove button before the fields. Enter the new
      // row's cells directly rather than landing on that action first.
      const first = cells.findIndex((cell) => target.contains(cell));
      if (first >= 0) next = cells[first - (event.shiftKey ? 1 : 0)];
    }
    // At either boundary, keep normal browser navigation out of the grid.
    if (!next) return;
    event.preventDefault();
    next.focus();
  };

  const cropByProduct = useMemo(() => {
    const map = new Map<string, string>();
    for (const o of pricingOptions) {
      if (!map.has(o.product_id)) {
        map.set(o.product_id, o.crop.toLowerCase());
      }
    }
    return map;
  }, [pricingOptions]);

  // Set of packaging product IDs for fast lookup
  const packagingIds = useMemo(
    () => new Set(packagingProducts.map((p) => p.id)),
    [packagingProducts]
  );

  const productSelectOptions = useMemo<SelectOption[]>(() => {
    const seen = new Map<string, { id: string; name: string }>();
    for (const o of pricingOptions) {
      if (!seen.has(o.product_id)) {
        seen.set(o.product_id, { id: o.product_id, name: o.product_name });
      }
    }
    // Merge packaging products (not in pricing table)
    for (const p of packagingProducts) {
      if (!seen.has(p.id)) {
        seen.set(p.id, { id: p.id, name: p.product_name });
      }
    }
    return Array.from(seen.values())
      .sort((a, b) => {
        const ra = productSortRank(a.name);
        const rb = productSortRank(b.name);
        if (ra !== rb) return ra - rb;
        return a.name.localeCompare(b.name);
      })
      .map((p) => ({ value: p.id, label: p.name }));
  }, [pricingOptions, packagingProducts]);

  const treatmentSelectByProduct = useMemo(() => {
    const map = new Map<string, SelectOption[]>();
    for (const o of pricingOptions) {
      if (!map.has(o.product_id)) map.set(o.product_id, []);
      const arr = map.get(o.product_id)!;
      if (!arr.some((t) => t.value === o.treatment_id)) {
        arr.push({ value: o.treatment_id, label: o.treatment_name });
      }
    }
    return map;
  }, [pricingOptions]);

  // NO_TREATMENT name constant for display (id comes from prop)
  const NO_TREATMENT_NAME = "NO_TREATMENT";

  const updateItem = (index: number, patch: Partial<ShipmentItem>) => {
    if (disabled) return;
    const next = items.map((it, i) => (i === index ? { ...it, ...patch } : it));
    onChange(next);
  };

  const handleProductChange = (index: number, productId: string) => {
    if (disabled) return;

    // Look up product name from pricing options OR packaging products
    let productName = "";
    const pricingOpt = pricingOptions.find((o) => o.product_id === productId);
    if (pricingOpt) {
      productName = pricingOpt.product_name;
    } else {
      const pkgOpt = packagingProducts.find((p) => p.id === productId);
      if (pkgOpt) productName = pkgOpt.product_name;
    }

    let treatmentId = "";
    let treatmentName = "";

    if (packagingIds.has(productId) && noTreatmentId) {
      // Packaging product → auto-assign NO_TREATMENT
      treatmentId = noTreatmentId;
      treatmentName = NO_TREATMENT_NAME;
    } else {
      // Normal seed product — auto-select if only one treatment
      const treatments = treatmentSelectByProduct.get(productId) ?? [];
      if (treatments.length === 1) {
        treatmentId = treatments[0].value;
        treatmentName = treatments[0].label;
      }
    }

    const crop = cropByProduct.get(productId) ?? "";
    updateItem(index, {
      productId,
      product: productName,
      treatmentId,
      treatment: treatmentName,

    });
  };

  const handleTreatmentChange = (index: number, treatmentId: string) => {
    if (disabled) return;
    const opt = pricingOptions.find((o) => o.treatment_id === treatmentId);
    updateItem(index, {
      treatmentId,
      treatment: opt?.treatment_name ?? "",
    });
  };

  const addRow = () => {
    if (disabled) return;
    const row = createEmptyShipmentItem();
    addedRowId.current = row.id;
    onChange([...items, row]);
  };

  const removeRow = (index: number) => {
    if (disabled) return;
    if (items.length <= 1) {
      onChange([createEmptyShipmentItem()]);
      return;
    }
    onChange(items.filter((_, i) => i !== index));
  };

  return (
    <>
      {/* ---- Desktop: table layout ---- */}
      <div className={styles.wrapper} ref={desktopRef} onKeyDown={handleCellTab}>
        <table className={styles.table}>
          <colgroup>
            <col style={{ width: "28%" }} />
            <col style={{ width: "22%" }} />
            <col style={{ width: "11%" }} />
            <col style={{ width: "15%" }} />
            <col style={{ width: "16%" }} />
            <col style={{ width: "8%" }} />
          </colgroup>
          <thead>
            <tr>
              <th>Product</th>
              <th className={styles.colTreatment}>Treatment</th>
              <th className={styles.colNum}>Units</th>

              <th className={styles.colTreatment}>Pkg</th>
              <th className={styles.colAction}></th>
            </tr>
          </thead>
          <tbody>
            {items.map((item, i) => {
              const treatmentOptions =
                treatmentSelectByProduct.get(item.productId) ?? [];
              const errors = rowErrors[item.id] ?? {};
              const noTreat = packagingIds.has(item.productId);
              return (
                <tr key={item.id} data-shipment-row={item.id} tabIndex={-1} aria-label={`Shipment item ${i + 1}`}>
                  <td>
                    <div className={errors.product ? styles.errorWrap : ""}>
                      <SearchableSelect
                        options={productSelectOptions}
                        value={item.productId}
                        onChange={(v) => handleProductChange(i, v)}
                        placeholder="Select product…"
                        disabled={disabled}
                        retainFocusOnSelect
                      />
                    </div>
                  </td>
                  <td>
                    {noTreat ? (
                      <span className={styles.naText}>N/A</span>
                    ) : (
                      <div className={errors.treatment ? styles.errorWrap : ""}>
                        <SearchableSelect
                          options={treatmentOptions}
                          value={item.treatmentId}
                          onChange={(v) => handleTreatmentChange(i, v)}
                          placeholder="Select treatment…"
                          disabled={disabled || !item.productId}
                          retainFocusOnSelect
                        />
                      </div>
                    )}
                  </td>
                  <td>
                    <input
                      className={`${styles.numInput} ${errors.units ? styles.inputError : ""}`}
                      type="number"
                      step={1}
                      value={item.units || ""}
                      placeholder="0"
                      disabled={disabled}
                      onChange={(e) =>
                        updateItem(i, {
                          units: parseInt(e.target.value) || 0,
                        })
                      }
                    />
                  </td>

                  <td>
                    <select
                      className={styles.sizeSelect}
                      value={item.packageType}
                      disabled={disabled}
                      onChange={(e) => updateItem(i, { packageType: e.target.value as "bag" | "tote" })}
                    >
                      <option value="bag">Bag</option>
                      <option value="tote">Seedpak</option>
                    </select>
                  </td>
                  <td style={{ textAlign: "center" }}>
                    <button
                      className={styles.removeBtn}
                      onClick={() => removeRow(i)}
                      title="Remove row"
                      disabled={disabled}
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

      {/* ---- Mobile: card layout ---- */}
      <div className={styles.cardList} ref={mobileRef} onKeyDown={handleCellTab}>
        {items.map((item, i) => {
          const treatmentOptions =
            treatmentSelectByProduct.get(item.productId) ?? [];
          const errors = rowErrors[item.id] ?? {};
          const noTreat = packagingIds.has(item.productId);
          const isCornMobile = cropByProduct.get(item.productId) === "corn";
          return (
            <div key={item.id} className={styles.card} data-shipment-row={item.id} tabIndex={-1} aria-label={`Shipment item ${i + 1}`}>
              <div className={styles.cardHeader}>
                <span className={styles.cardIndex}>Item {i + 1}</span>
                <button
                  className={styles.cardRemoveBtn}
                  onClick={() => removeRow(i)}
                  title="Remove row"
                  disabled={disabled}
                >
                  ×
                </button>
              </div>
              <div className={styles.cardField}>
                <label className={styles.cardLabel}>Product</label>
                <div className={errors.product ? styles.errorWrap : ""}>
                  <SearchableSelect
                    options={productSelectOptions}
                    value={item.productId}
                    onChange={(v) => handleProductChange(i, v)}
                    placeholder="Select product…"
                    disabled={disabled}
                    retainFocusOnSelect
                  />
                </div>
                {errors.product && (
                  <span className={styles.errorText}>Select a product</span>
                )}
              </div>
              {noTreat ? null : (
                <div className={styles.cardField}>
                  <label className={styles.cardLabel}>Treatment</label>
                  <div className={errors.treatment ? styles.errorWrap : ""}>
                    <SearchableSelect
                      options={treatmentOptions}
                      value={item.treatmentId}
                      onChange={(v) => handleTreatmentChange(i, v)}
                      placeholder="Select treatment…"
                      disabled={disabled || !item.productId}
                      retainFocusOnSelect
                    />
                  </div>
                  {errors.treatment && (
                    <span className={styles.errorText}>Select a treatment</span>
                  )}
                </div>
              )}
              <div className={styles.cardField}>
                <label className={styles.cardLabel}>Units</label>
                <input
                  className={`${styles.cardNumInput} ${errors.units ? styles.inputError : ""}`}
                  type="number"
                  step={1}
                  value={item.units || ""}
                  placeholder="Units"
                  disabled={disabled}
                  onChange={(e) =>
                    updateItem(i, {
                      units: parseInt(e.target.value) || 0,
                    })
                  }
                />
                {errors.units && (
                  <span className={styles.errorText}>Enter a non-zero integer</span>
                )}
              </div>

              <div className={styles.cardField}>
                <label className={styles.cardLabel}>Package Type</label>
                <select
                  className={styles.cardSizeSelect}
                  value={item.packageType}
                  disabled={disabled}
                  onChange={(e) => updateItem(i, { packageType: e.target.value as "bag" | "tote" })}
                >
                  <option value="bag">Bag</option>
                  <option value="tote">Seedpak</option>
                </select>
              </div>
            </div>
          );
        })}
      </div>

      <button type="button" className={styles.addBtn} onClick={addRow} disabled={disabled}>
        + Add Row
      </button>
    </>
  );
}
