import { WRITE_CONTRACT, writeTransaction } from "@/lib/transactions";
import { tool, jsonSchema } from "ai";
import type { SupabaseClient } from "@supabase/supabase-js";

// ─── Confirmation guard ───────────────────────────────────────────────────────

const CONFIRM_PATTERNS = [
  /\byes\b/i,
  /\bconfirm\b/i,
  /\bconvert it\b/i,
  /\byes,?\s*convert\b/i,
  /\bsave as delivery\b/i,
  /\bmake it a real delivery\b/i,
  /\blooks good\b/i,
  /\bcorrect\b/i,
  /\bgo ahead\b/i,
  /\bdo it\b/i,
  /\byep\b/i,
  /\byup\b/i,
];

function isConfirmation(text: string): boolean {
  return CONFIRM_PATTERNS.some((p) => p.test(text));
}

// ─── Input / Output types ─────────────────────────────────────────────────────

interface ToolInput {
  staged_delivery_id: string;
  confirmation_text: string;
}

interface ToolOutput {
  success: boolean;
  staged_delivery_id: string;
  delivery_ids: string[];
  delivery_id: string | null;
  delivery_rows_created: number;
  customer_name: string | null;
  converted_at: string | null;
  print_url: string | null;
  not_confirmed?: boolean;
  tool_error?: boolean;
  tool_error_message?: string;
}

interface StagedDeliveryViewRow {
  staged_delivery_id: string;
  staged_date: string;
  customer_id: string;
  customer_name: string;
  farm_name: string | null;
  notes: string | null;
  status: string;
  season_year: number;
  product_id: string;
  treatment_id: string;

  package_type: string;
  units_staged: number;
}

// ─── Delivery row shape for insert ───────────────────────────────────────────

interface DeliveryInsertRow {
  delivery_date: string;
  season_year: number;
  customer_id: string;
  product_id: string;
  treatment_id: string;
  units_delivered: number;

  package_type: string;
  order_id: string | null;
  order_item_id: string | null;
  notes: string | null;
  delivery_header_id: string | null;
}

// ─── Tool factory ─────────────────────────────────────────────────────────────

export function makeConvertConfirmedStagedDeliveryTool(
  userClient: SupabaseClient,
  serviceClient: SupabaseClient,
  userId: string,
  threadId: string,
  userMessage: string
) {
  return tool<ToolInput, ToolOutput>({
    description:
      "Converts a confirmed staged delivery into an actual delivery by running order matching, " +
      "inserting delivery rows, and marking the staged delivery as converted. " +
      "Call this tool ONLY after the user has explicitly confirmed conversion of a specific staged delivery. " +
      "Requires a staged_delivery_id from prepare_staged_delivery_conversion where status was 'ready_for_confirmation'.",
    inputSchema: jsonSchema<ToolInput>({
      type: "object",
      properties: {
        staged_delivery_id: {
          type: "string",
          description:
            "The staged_delivery_id from prepare_staged_delivery_conversion output where status was 'ready_for_confirmation'.",
        },
        confirmation_text: {
          type: "string",
          description:
            "The exact text of the user's confirmation message — 'yes', 'confirm', 'looks good', etc.",
        },
      },
      required: ["staged_delivery_id", "confirmation_text"],
      additionalProperties: false,
    }),

    execute: async (input: ToolInput): Promise<ToolOutput> => {
      const log = async (
        out: ToolOutput,
        status: string,
        errorMsg: string | null
      ): Promise<ToolOutput> => {
        await serviceClient.from("agent_tool_calls").insert({
          thread_id: threadId,
          message_id: null,
          user_id: userId,
          tool_name: "convert_confirmed_staged_delivery",
          input_json: input,
          output_json: out,
          status,
          error_message: errorMsg,
        });
        return out;
      };

      // ── Step 1: Confirmation guard ────────────────────────────────────────
      if (!isConfirmation(input.confirmation_text) && !isConfirmation(userMessage)) {
        const out: ToolOutput = {
          success: false,
          staged_delivery_id: input.staged_delivery_id,
          delivery_ids: [],
          delivery_id: null,
          delivery_rows_created: 0,
          customer_name: null,
          converted_at: null,
          print_url: null,
          not_confirmed: true,
        };
        return log(out, "not_confirmed", null);
      }

      // Require a current-contract preparation in this chat. A confirmation of an
      // old size-dependent summary must not authorize the changed allocation policy.
      const { data: preparations, error: preparationError } = await userClient
        .from("agent_tool_calls")
        .select("output_json")
        .eq("tool_name", "prepare_staged_delivery_conversion")
        .eq("thread_id", threadId)
        .eq("user_id", userId)
        .contains("output_json", { staged_delivery_id: input.staged_delivery_id, status: "ready_for_confirmation", contract_version: WRITE_CONTRACT })
        .order("created_at", { ascending: false })
        .limit(1);
      if (preparationError || !preparations?.length) {
        const msg = "Conversion summary is outdated or unavailable. Run prepare_staged_delivery_conversion again and ask the user to confirm the refreshed summary.";
        return log({ success: false, staged_delivery_id: input.staged_delivery_id, delivery_ids: [], delivery_id: null, delivery_rows_created: 0, customer_name: null, converted_at: null, print_url: null, tool_error: true, tool_error_message: msg }, "error", msg);
      }

      // ── Step 2: Fetch staged delivery rows via userClient (RLS-enforced) ─
      const { data: viewData, error: viewError } = await userClient
        .from("v_staged_deliveries")
        .select(
          "staged_delivery_id, staged_date, customer_id, customer_name, farm_name, notes, status, season_year, product_id, treatment_id, package_type, units_staged"
        )
        .eq("staged_delivery_id", input.staged_delivery_id);

      if (viewError) {
        const out: ToolOutput = {
          success: false,
          staged_delivery_id: input.staged_delivery_id,
          delivery_ids: [],
          delivery_id: null,
          delivery_rows_created: 0,
          customer_name: null,
          converted_at: null,
          print_url: null,
          tool_error: true,
          tool_error_message: `Failed to fetch staged delivery: ${viewError.message}`,
        };
        return log(out, "error", viewError.message);
      }

      const rows = (viewData ?? []) as StagedDeliveryViewRow[];

      if (rows.length === 0) {
        const out: ToolOutput = {
          success: false,
          staged_delivery_id: input.staged_delivery_id,
          delivery_ids: [],
          delivery_id: null,
          delivery_rows_created: 0,
          customer_name: null,
          converted_at: null,
          print_url: null,
          tool_error: true,
          tool_error_message:
            "Staged delivery not found or does not belong to this account.",
        };
        return log(out, "error", "not_found");
      }

      const anchor = rows[0];

      let result;
      try {
        result = await writeTransaction(userClient, "convert", { id: input.staged_delivery_id });
      } catch (err) {
        const msg = err instanceof Error ? err.message : "Conversion failed";
        const out: ToolOutput = { success: false, staged_delivery_id: input.staged_delivery_id, delivery_ids: [], delivery_id: null, delivery_rows_created: 0, customer_name: anchor.customer_name, converted_at: null, print_url: null, tool_error: true, tool_error_message: msg };
        return log(out, "error", msg);
      }
      const deliveryIds = result.ids!;
      const convertedAt = result.converted_at!;

      // ── Step 9: Build print URL and return ───────────────────────────────
      const firstDeliveryId = deliveryIds[0] ?? null;
      const printUrl = firstDeliveryId ? `/deliveries/print/${firstDeliveryId}` : null;

      const out: ToolOutput = {
        success: true,
        staged_delivery_id: input.staged_delivery_id,
        delivery_ids: deliveryIds,
        delivery_id: firstDeliveryId,
        delivery_rows_created: deliveryIds.length,
        customer_name: anchor.customer_name,
        converted_at: convertedAt,
        print_url: printUrl,
      };
      return log(out, "success", null);
    },
  });
}
