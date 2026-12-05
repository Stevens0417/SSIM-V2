import { writeTransaction } from "@/lib/transactions";
import { getSupabaseBrowserClient } from "@/lib/supabase/browserClient";

export interface ReplantInsert {
  return_date: string;
  season_year: number;
  customer_id: string;
  product_id: string;
  treatment_id: string;
  units_returned: number;

  package_type: string;
  order_id: string | null;
  order_item_id: string | null;
  notes: string | null;
}

export interface CreateReplantsResult {
  ids: string[];
}

export async function createReplants(
  rows: ReplantInsert[]
): Promise<CreateReplantsResult> {
  if (!rows.length) throw new Error("Movement items required");
  const { customer_id, return_date, season_year, notes } = rows[0];
  const result = await writeTransaction(getSupabaseBrowserClient(), "movement", { kind: "returns", header: { customer_id, return_date, season_year, notes }, lines: rows });
  return { ids: result.ids! };
}

/* ---- Fetch replants from view ---- */

export interface ReplantViewRow {
  return_id: string;
  return_date: string;
  season_year: number;
  customer_id: string;
  customer_name: string;
  product_id: string;
  product_name: string;
  treatment_id: string;
  treatment_name: string;
  units_returned: number;

  package_type: string;
  order_id: string | null;
  order_item_id: string | null;
  notes: string | null;
  created_at: string;
  updated_at: string;
}

export async function fetchReplantsThisSeason(): Promise<ReplantViewRow[]> {
  const supabase = getSupabaseBrowserClient();

  const { data, error } = await supabase
    .from("v_returns_this_season")
    .select("*");

  if (error) {
    throw new Error(error.message || "Failed to load replants");
  }

  // Sort client-side: return_date DESC, then customer_name ASC
  const rows = (data ?? []) as ReplantViewRow[];
  rows.sort((a, b) => {
    // Date descending
    const dateCompare = b.return_date.localeCompare(a.return_date);
    if (dateCompare !== 0) return dateCompare;
    // Customer ascending
    return a.customer_name.localeCompare(b.customer_name);
  });

  return rows;
}

/* ---- Update a replant ---- */

export interface ReplantUpdate {
  return_date: string;
  customer_id: string;
  product_id: string;
  treatment_id: string;
  units_returned: number;

  package_type: string;
  notes: string | null;
}

export async function updateReplant(
  returnId: string,
  updates: ReplantUpdate
): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "edit_movements", { kind: "returns", updates: [{ id: returnId, data: updates }] });
}

/* ---- Delete a replant ---- */

export async function deleteReplant(returnId: string): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "delete_entity", { table: "returns", id: returnId });
}
