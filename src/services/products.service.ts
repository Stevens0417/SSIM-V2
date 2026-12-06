import { getSupabaseBrowserClient } from "@/lib/supabase/browserClient";
import { normalizeChu } from "./pricing.service";

export interface ProductPrintMetadata {
  id: string;
  product_name: string;
  chu: number | null;
  seed_trait: string | null;
}

/** Read product facts only; historical order pricing never comes from this lookup. */
export async function fetchProductPrintMetadata(ids: string[]): Promise<ProductPrintMetadata[]> {
  if (ids.length === 0) return [];
  const { data, error } = await getSupabaseBrowserClient().from("products")
    .select("id, product_name, chu, seed_trait").in("id", [...new Set(ids)]);
  if (error) throw new Error(error.message || "Failed to load product print metadata");
  return (data ?? []).map(row => ({ ...row, chu: normalizeChu(row.chu) })) as ProductPrintMetadata[];
}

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
