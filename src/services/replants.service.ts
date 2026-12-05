import { writeTransaction } from "@/lib/transactions";
import { getSupabaseBrowserClient } from "@/lib/supabase/browserClient";

export interface ReplantEntryInsert {
  original_delivery_id?: string | null;
  original_return_id?: string | null;
  replant_date: string;
  season_year: number;
  customer_id: string;
  product_id: string;
  treatment_id: string;
  units_replanted: number;

  package_type: string;
  order_id: string | null;
  order_item_id: string | null;
  notes: string | null;
}

export interface CreateReplantEntriesResult {
  ids: string[];
}

export async function createReplantEntries(
  rows: ReplantEntryInsert[]
): Promise<CreateReplantEntriesResult> {
  if (!rows.length) throw new Error("Movement items required");
  const { customer_id, replant_date, season_year, notes } = rows[0];
  const result = await writeTransaction(getSupabaseBrowserClient(), "movement", { kind: "replants", header: { customer_id, replant_date, season_year, notes }, lines: rows });
  return { ids: result.ids! };
}

/* ---- Fetch replants from view ---- */

export interface ReplantViewRow {
  replant_id: string;
  replant_date: string;
  season_year: number;
  customer_id: string;
  customer_name: string;
  product_id: string;
  product_name: string;
  treatment_id: string;
  treatment_name: string;
  units_replanted: number;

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
    .from("v_replants_this_season")
    .select("*");

  if (error) {
    throw new Error(error.message || "Failed to load replants");
  }

  // Sort client-side: replant_date DESC, then customer_name ASC
  const rows = (data ?? []) as ReplantViewRow[];
  rows.sort((a, b) => {
    const dateCompare = b.replant_date.localeCompare(a.replant_date);
    if (dateCompare !== 0) return dateCompare;
    return a.customer_name.localeCompare(b.customer_name);
  });

  return rows;
}

/* ---- Update a replant ---- */

export interface ReplantEntryUpdate {
  replant_date: string;
  customer_id: string;
  product_id: string;
  treatment_id: string;
  units_replanted: number;

  package_type: string;
  notes: string | null;
}

export async function updateReplantEntry(
  replantId: string,
  updates: ReplantEntryUpdate
): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "edit_movements", { kind: "replants", updates: [{ id: replantId, data: updates }] });
}

/* ---- Delete a replant ---- */

export async function deleteReplantEntry(replantId: string): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "delete_entity", { table: "replants", id: replantId });
}
