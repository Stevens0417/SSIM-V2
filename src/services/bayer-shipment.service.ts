import { writeTransaction } from "@/lib/transactions";
import { getSupabaseBrowserClient } from "@/lib/supabase/browserClient";

export interface ShipmentHeaderInsert {
  shipment_date: string;
  shipment_number: string;
  season_year: number;
}

export interface ShipmentItemInsert {
  id?: string;
  new_item?: boolean;
  shipment_id: string;
  product_id: string;
  treatment_id: string;
  units_received: number;

  package_type: string;
}

export interface CreateShipmentResult {
  shipmentId: string;
  itemCount: number;
}

/** All supported receipt ingestion rejects duplicate operational keys before saving. */
export function validateReceiptItems(items: Omit<ShipmentItemInsert, "shipment_id">[]): void {
  const keys = new Set<string>();
  for (const item of items) {
    if (!Number.isInteger(item.units_received)) throw new Error("Received units must be a signed whole number.");
    const key = JSON.stringify([item.product_id, item.treatment_id, item.package_type]);
    if (keys.has(key)) throw new Error("Duplicate receipt line: combine units for the same product, treatment and package before saving.");
    keys.add(key);
  }
}

export async function createBayerShipment(
  header: ShipmentHeaderInsert,
  items: Omit<ShipmentItemInsert, "shipment_id">[]
): Promise<CreateShipmentResult> {
  validateReceiptItems(items);
  const result = await writeTransaction(getSupabaseBrowserClient(), "save_shipment", { header, items });
  return { shipmentId: result.id!, itemCount: result.itemCount! };
}

/* ---- Fetch distinct seasons that have shipments ---- */

export async function fetchShipmentSeasons(): Promise<number[]> {
  const supabase = getSupabaseBrowserClient();

  const { data, error } = await supabase
    .from("v_bayer_shipments_headers")
    .select("season_year");

  if (error) throw new Error(error.message || "Failed to load seasons");

  // Dedupe + sort descending (view may return one row per shipment)
  const unique = [...new Set((data ?? []).map((r) => r.season_year as number))];
  unique.sort((a, b) => b - a);
  return unique;
}

/* ---- Fetch shipments from view ---- */

export interface ShipmentViewRow {
  shipment_id: string;
  shipment_date: string;
  season_year: number;
  shipment_number: string;
  shipment_item_id: string;
  product_id: string;
  product_name: string;
  treatment_id: string;
  treatment_name: string;
  units_received: number;

  package_type: string;
  is_verified: boolean;
  verified_at: string | null;
  verified_by: string | null;
  created_at: string;
  updated_at: string;
}

export async function fetchBayerShipments(
  seasonYear: number
): Promise<ShipmentViewRow[]> {
  const supabase = getSupabaseBrowserClient();

  const { data, error } = await supabase
    .from("v_bayer_shipments")
    .select("*")
    .eq("season_year", seasonYear);

  if (error) {
    throw new Error(error.message || "Failed to load shipments");
  }

  const rows = (data ?? []) as ShipmentViewRow[];
  rows.sort((a, b) => {
    const dateCompare = b.shipment_date.localeCompare(a.shipment_date);
    if (dateCompare !== 0) return dateCompare;
    return a.shipment_number.localeCompare(b.shipment_number);
  });

  return rows;
}

/* ---- Atomic shipment edit retaining receipt IDs and verification ---- */

export async function updateBayerShipment(
  shipmentId: string,
  header: ShipmentHeaderInsert,
  items: Omit<ShipmentItemInsert, "shipment_id">[]
): Promise<CreateShipmentResult> {
  validateReceiptItems(items);
  const result = await writeTransaction(getSupabaseBrowserClient(), "save_shipment", { id: shipmentId, header, items });
  return { shipmentId: result.id!, itemCount: result.itemCount! };
}

/* ---- Delete a shipment (cascade deletes items) ---- */

export async function deleteBayerShipment(
  shipmentId: string
): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "delete_entity", { table: "bayer_shipments", id: shipmentId });
}

/* ---- Fetch packaging products (crop = 'packaging') ---- */

export interface PackagingProduct {
  id: string;
  product_name: string;
}

export async function fetchPackagingProducts(): Promise<PackagingProduct[]> {
  const supabase = getSupabaseBrowserClient();
  const { data, error } = await supabase
    .from("products")
    .select("id, product_name")
    .eq("crop", "packaging")
    .order("product_name");

  if (error) throw new Error(error.message || "Failed to load packaging products");
  return (data ?? []) as PackagingProduct[];
}

/* ---- Fetch NO_TREATMENT id (call once on page init) ---- */

export async function fetchNoTreatmentId(): Promise<string | null> {
  const supabase = getSupabaseBrowserClient();
  const { data, error } = await supabase
    .from("treatments")
    .select("id")
    .eq("treatment_name", "NO_TREATMENT")
    .maybeSingle();

  if (error) {
    console.error("[fetchNoTreatmentId] Supabase error:", error.message);
    return null;
  }
  return data?.id ?? null;
}

/* ---- Toggle verification on a shipment item ---- */

export async function verifyShipmentItem(
  shipmentItemId: string,
  verified: boolean
): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "verify_receipt", { id: shipmentItemId, verified });
}

/* ---- Year-End Totals ---- */

export interface YearEndTotalRow {
  season_year: number;
  product_id: string;
  product_name: string;
  treatment_id: string;
  treatment_name: string;

  package_type: string;
  net_units: number;
  is_verified: boolean;
  verified_at: string | null;
  verified_by: string | null;
}

export async function fetchYearEndTotals(
  seasonYear: number
): Promise<YearEndTotalRow[]> {
  const supabase = getSupabaseBrowserClient();

  const { data, error } = await supabase
    .from("v_bayer_year_end_totals")
    .select("*")
    .eq("season_year", seasonYear)
    .order("product_name", { ascending: true })
    .order("treatment_name", { ascending: true });

  if (error) {
    throw new Error(error.message || "Failed to load year-end totals");
  }

  return (data ?? []) as YearEndTotalRow[];
}

/* ---- Upsert year-end verification ---- */

export async function upsertYearEndVerification(
  seasonYear: number,
  productId: string,
  treatmentId: string,

  packageType: string,
  isVerified: boolean
): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "verify_yearend", { season_year: seasonYear, product_id: productId, treatment_id: treatmentId, package_type: packageType, verified: isVerified });
}
