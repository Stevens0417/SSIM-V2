"use client";

import styles from "./OrderPrintView.module.css";
import { useOrderPrintRows } from "./useOrderPrintRows";

function fmt(n: number): string {
  return n.toLocaleString("en-CA", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

export interface PrintItem {
  product: string;
  units: number;

  packageType: string;
  treatment: string;
  retailPricePerUnit: number;
  pricePerUnitAfterPrograms?: number;
  /** Legacy net field is accepted but never used as gross retail. */
  lineTotal?: number;
  retailLineTotal?: number;
  finalLineTotal?: number;
  chu?: number | null;
  seedTrait?: string | null;
  printSeedSize?: string;
}

export interface PrintTotals {
  totalUnits: number;
  subtotalBeforeDiscounts: number;
  brandGrowerDiscountTotal: number;
  toteBulkDiscountTotal: number;
  subtotalAfterDiscountsBeforeEarlyPay: number;
  earlyPayDiscountTotal: number;
  totalAfterAllDiscounts: number;
}

export interface PrintCustomer {
  name: string;
  farmName: string;
  tsaNumber: string;
  phone: string;
  address: string;
  city: string;
  province: string;
  postalCode: string;
}

interface Props {
  orderDate: string;
  seasonYear: number | null;
  customer: PrintCustomer;
  notes: string;
  items: PrintItem[];
  brandGrowerPct: number;
  earlyPayPct: number;
  totals: PrintTotals;
  onLayoutReady?: (ready: boolean) => void;
}

export default function OrderPrintView({
  orderDate,
  seasonYear,
  customer,
  notes,
  items,
  brandGrowerPct,
  earlyPayPct,
  totals,
  onLayoutReady,
}: Props) {
  const { pageRef, sectionRef, tableRef, footerRef, fill, multiPage, ready } = useOrderPrintRows(items.length, JSON.stringify(items), onLayoutReady);
  const retailTotals = items.map(it => Math.round(it.retailPricePerUnit * it.units * 100) / 100);
  const totalRetail = Math.round(retailTotals.reduce((sum, value) => sum + value, 0) * 100) / 100;
  return (
    <div ref={pageRef} data-print-layout-ready={ready} className={`${styles.page} ${multiPage ? styles.pageMulti : ""}`}>
      {/* ---- Header ---- */}
      <div className={styles.header}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img
          className={styles.logo}
          src="/assets/logos/dekalb.png"
          alt="DEKALB"
        />
        <div className={styles.headerText}>
          <div className={styles.headerLine1}>
            {seasonYear ?? ""} Seed Commitment Form
          </div>
          <div className={styles.headerLine2}>Travis Stevens</div>
          <div className={styles.headerLine3}>Stevens Seeds</div>
          <div className={styles.headerLine4}>
            29511 Dawn Mills Rd Dresden Ontario N0P 1M0
          </div>
          <div className={styles.headerLine4}>226-627-7333</div>
        </div>
      </div>

      {/* ---- Grower Information ---- */}
      <div className={`${styles.section} ${styles.sectionGrower}`}>
        <div className={styles.sectionTitle}>Grower Information</div>
        <div className={styles.sectionBody}>
          <div className={styles.infoGrid}>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Name:</span>
              <span className={styles.infoValue}>{customer.name}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Farm Name:</span>
              <span className={styles.infoValue}>{customer.farmName}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>TSA #:</span>
              <span className={styles.infoValue}>{customer.tsaNumber}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Address:</span>
              <span className={styles.infoValue}>{customer.address}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>City:</span>
              <span className={styles.infoValue}>{customer.city}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Province:</span>
              <span className={styles.infoValue}>{customer.province}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Postal Code:</span>
              <span className={styles.infoValue}>{customer.postalCode}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Telephone:</span>
              <span className={styles.infoValue}>{customer.phone}</span>
            </div>
            <div className={styles.infoRow}>
              <span className={styles.infoLabel}>Date:</span>
              <span className={styles.infoValue}>{orderDate}</span>
            </div>
          </div>
        </div>
      </div>

      {/* ---- Order Items ---- */}
      <div ref={sectionRef} className={`${styles.section} ${multiPage ? styles.sectionItemsMulti : styles.sectionItems}`}>
        <div className={styles.sectionTitle}>Order Items</div>
        <table ref={tableRef} className={styles.itemsTable}>
          <colgroup>
            {[15, 8, 5, 8, 8, 9, 11, 10, 13, 13].map((width, i) => <col key={i} style={{ width: `${width}%` }} />)}
          </colgroup>
          <thead>
            <tr>
              <th>Product</th><th className={styles.numCell}>Quantity</th><th className={styles.numCell}>CHU</th>
              <th>Seed Size</th><th>Package Type</th><th>Seed Treat.</th><th>Seed Trait</th>
              <th className={styles.numCell}>Price</th><th className={styles.numCell}>Total Price</th>
              <th className={styles.numCell}>Price/Unit After All Programs</th>
            </tr>
          </thead>
          <tbody>
            {items.map((it, i) => (
              <tr key={i}>
                <td>{it.product}</td><td className={styles.numCell}>{fmt(it.units)}</td>
                <td className={styles.numCell}>{it.chu == null || !Number.isFinite(Number(it.chu)) ? "" : Number(it.chu).toLocaleString("en-CA", { maximumFractionDigits: 0 })}</td>
                <td>{it.printSeedSize ?? ""}</td><td>{it.packageType.toLowerCase() === "tote" ? "Seedpak" : it.packageType.toLowerCase() === "bag" ? "Bag" : it.packageType}</td>
                <td>{it.treatment}</td><td>{it.seedTrait ?? ""}</td>
                <td className={styles.numCell}>${fmt(it.retailPricePerUnit)}</td>
                <td className={styles.numCell}>${fmt(retailTotals[i])}</td>
                <td className={styles.numCell}>${fmt(it.finalLineTotal != null && it.units > 0 ? it.finalLineTotal / it.units : it.pricePerUnitAfterPrograms ?? 0)}</td>
              </tr>
            ))}
            {Array.from({ length: fill.count }).map((_, i) => (
              <tr key={`empty-${i}`} data-order-blank className={styles.emptyRow}>
                {Array.from({ length: 10 }, (_, col) => <td key={col} style={fill.height == null ? undefined : { height: fill.height }} />)}
              </tr>
            ))}
            <tr ref={footerRef} className={styles.totalRow}>
              <td>TOTAL</td><td className={styles.numCell}>{fmt(totals.totalUnits)}</td>
              <td colSpan={6}></td><td className={styles.numCell}>${fmt(totalRetail)}</td><td></td>
            </tr>
          </tbody>
        </table>
      </div>

      {/* ---- Program Discounts ---- */}
        <div className={`${styles.section} ${styles.sectionDiscounts} ${multiPage ? styles.footerBlock : ""}`}>
          <div className={styles.sectionTitle}>Program Discounts</div>
          <div className={styles.discountsBody}>
            <div className={styles.discountsGrid}>
              <span className={styles.discountLabel}>Subtotal before discounts</span>
              <span className={styles.discountValue}>${fmt(totals.subtotalBeforeDiscounts)}</span>

              <span className={styles.discountLabel}>
                Brand Grower discount ({brandGrowerPct}%)
              </span>
              <span className={styles.discountValue}>
                &minus;${fmt(totals.brandGrowerDiscountTotal)}
              </span>

              <span className={styles.discountLabel}>Tote / Bulk discount</span>
              <span className={styles.discountValue}>
                &minus;${fmt(totals.toteBulkDiscountTotal)}
              </span>

              <div className={styles.discountDivider} />

              <span className={`${styles.discountLabel} ${styles.discountBold}`}>
                Subtotal after discounts
              </span>
              <span className={`${styles.discountValue} ${styles.discountBold}`}>
                ${fmt(totals.subtotalAfterDiscountsBeforeEarlyPay)}
              </span>

              <span className={styles.discountLabel}>
                Early Pay discount ({earlyPayPct}%)
              </span>
              <span className={styles.discountValue}>
                &minus;${fmt(totals.earlyPayDiscountTotal)}
              </span>

              <div className={styles.discountDivider} />

              <span className={`${styles.discountLabel} ${styles.grandTotal}`}>
                Total after all discounts
              </span>
              <span className={`${styles.discountValue} ${styles.grandTotal}`}>
                ${fmt(totals.totalAfterAllDiscounts)}
              </span>
            </div>
          </div>
        </div>

        {/* ---- Comments ---- */}
        <div className={`${styles.section} ${styles.sectionComments}`}>
          <div className={styles.sectionTitle}>Comments</div>
          <div className={styles.sectionBody}>
            <div className={styles.commentsBox}>{notes || "\u00A0"}</div>
          </div>
        </div>

        {/* ---- Signatures ---- */}
        <div className={`${styles.section} ${styles.sectionSignatures}`}>
          <div className={styles.sectionTitle}>Signatures</div>
          <div className={styles.sectionBody}>
            <div className={styles.sigGrid}>
              <div className={styles.sigLine}>
                <span className={styles.sigLabel}>Grower:</span>
                <span className={styles.sigBlank} />
              </div>
              <div className={styles.sigLine}>
                <span className={styles.sigLabel}>Date:</span>
                <span className={styles.sigBlank} />
              </div>
              <div className={styles.sigLine}>
                <span className={styles.sigLabel}>Dealer:</span>
                <span className={styles.sigBlank} />
              </div>
              <div className={styles.sigLine}>
                <span className={styles.sigLabel}>Date:</span>
                <span className={styles.sigBlank} />
              </div>
            </div>
          </div>
        </div>
    </div>
  );
}
