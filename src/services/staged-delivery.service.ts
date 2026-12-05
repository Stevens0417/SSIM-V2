import { writeTransaction } from "@/lib/transactions";
import { getSupabaseBrowserClient } from "@/lib/supabase/browserClient";

export interface StagedDeliveryItemInsert {
  product_id: string;
  treatment_id: string;

  package_type: string;
  units_staged: number;
}

export interface CreateStagedDeliveryResult {
  id: string;
}

export async function createStagedDelivery(
  header: {
    customer_id: string;
    season_year: number;
    staged_date: string;
    notes: string | null;
  },
  items: StagedDeliveryItemInsert[]
): Promise<CreateStagedDeliveryResult> {
  const result = await writeTransaction(getSupabaseBrowserClient(), "stage", { header, items });
  return { id: result.id! };
}

export interface StagedDeliveryRow {
  staged_delivery_id: string;
  staged_delivery_item_id: string;
  customer_id: string;
  customer_name: string;
  farm_name: string | null;
  season_year: number;
  staged_date: string;
  notes: string | null;
  status: string;
  product_id: string;
  product_name: string;
  treatment_id: string;
  treatment_name: string;

  package_type: string;
  units_staged: number;
  created_at: string;
}

export async function fetchStagedDeliveries(): Promise<StagedDeliveryRow[]> {
  const supabase = getSupabaseBrowserClient();

  const { data, error } = await supabase
    .from("v_staged_deliveries")
    .select("*")
    .eq("status", "in_progress")
    .order("staged_date", { ascending: false })
    .order("customer_name", { ascending: true });

  if (error) throw new Error(error.message || "Failed to load staged deliveries");
  return (data ?? []) as StagedDeliveryRow[];
}

export async function cancelStagedDelivery(id: string): Promise<void> {
  await writeTransaction(getSupabaseBrowserClient(), "cancel", { id });
}

export interface ConvertStagedDeliveryResult {
  deliveryRowsCreated: number;
}

export async function convertStagedDelivery(
  stagedDeliveryId: string
): Promise<ConvertStagedDeliveryResult> {
  const result = await writeTransaction(getSupabaseBrowserClient(), "convert", { id: stagedDeliveryId });
  return { deliveryRowsCreated: result.ids!.length };
}
