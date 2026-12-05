import type { SupabaseClient } from "@supabase/supabase-js";

export const WRITE_CONTRACT = "size-free-v1";

export interface WriteResult {
  id?: string;
  ids?: string[];
  header_id?: string;
  itemCount?: number;
  unmatched_lines?: number;
  staged_delivery_id?: string;
  converted_at?: string;
}

/** One idempotency key per logical request, retained across transport retries. */
export async function writeTransaction(
  client: SupabaseClient,
  operation: string,
  payload: unknown,
  requestId = crypto.randomUUID()
): Promise<WriteResult> {
  // A retry uses the same key and body. The DB returns the committed result if
  // the first response was lost; failures inside the RPC roll back everything.
  let lastError: unknown;
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const { data, error } = await client.rpc("ssim_write_v1", {
        p_operation: operation,
        p_payload: payload,
        p_request_id: requestId,
      });
      if (!error) return data as WriteResult;
      if (error.code && !["PGRST000", "PGRST001", "PGRST002"].includes(error.code)) {
        throw Object.assign(new Error(error.message), { definitive: true });
      }
      lastError = error;
    } catch (error) {
      if (error && typeof error === "object" && "definitive" in error) throw error;
      lastError = error;
    }
  }
  throw new Error(`Save outcome could not be confirmed. Refresh and check saved records before submitting again. Request: ${requestId}. ${lastError instanceof Error ? lastError.message : "Connection unavailable"}`);
}
