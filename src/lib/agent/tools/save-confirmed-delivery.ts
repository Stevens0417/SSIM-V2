import { WRITE_CONTRACT, writeTransaction } from "@/lib/transactions";
import { tool, jsonSchema } from "ai";
import type { SupabaseClient } from "@supabase/supabase-js";

// ─── Confirmation guard ───────────────────────────────────────────────────────

const CONFIRM_PATTERNS = [
  /\byes\b/i,
  /\bconfirm\b/i,
  /\bsave it\b/i,
  /\bsave delivery\b/i,
  /\bsave this\b/i,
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
  draft_id: string;
  confirmation_text: string;
}

interface ToolOutput {
  success: boolean;
  delivery_ids: string[];
  lines_saved: number;
  unmatched_lines: number;
  not_confirmed?: boolean;
  tool_error?: boolean;
  tool_error_message?: string;
}

// Shape of a resolved item stored in agent_tool_calls.output_json
interface StoredResolvedItem {
  product: { resolved_product_id: string | null; status: string };
  treatment: { resolved_treatment_id: string | null; status: string };

  package_type: { resolved_package_type: string | null; status: string };
  units_delivered: { resolved_units: number | null; status: string };
}

// Shape of the full draft output stored in agent_tool_calls.output_json
interface StoredDraftOutput {
  contract_version?: string;
  draft_type?: string;
  ready_for_confirmation: boolean;
  customer: { resolved_customer_id: string | null; status: string };
  delivery_date: { resolved_date: string | null; status: string };
  season_year: { resolved_season_year: number | null; status: string };
  items: StoredResolvedItem[];
}

// Shape of the draft input stored in agent_tool_calls.input_json
interface StoredDraftInput {
  notes?: string;
}

// ─── Server-side order matching ───────────────────────────────────────────────
// Port of findOrderLineMatches from orderMatching.service.ts that accepts
// a SupabaseClient instead of relying on getSupabaseBrowserClient().

interface SaveLine {
  product_id: string;
  treatment_id: string;

  package_type: string;
  units: number;
}

// ─── Logging helper ───────────────────────────────────────────────────────────

async function logCall(
  serviceClient: SupabaseClient,
  threadId: string,
  userId: string,
  input: ToolInput,
  output: ToolOutput,
  status: string,
  errorMessage: string | null
): Promise<void> {
  await serviceClient.from("agent_tool_calls").insert({
    thread_id: threadId,
    message_id: null,
    user_id: userId,
    tool_name: "save_confirmed_delivery",
    input_json: input,
    output_json: output,
    status,
    error_message: errorMessage,
  });
}

// ─── Tool factory ─────────────────────────────────────────────────────────────

export function makeSaveConfirmedDeliveryTool(
  userClient: SupabaseClient,
  serviceClient: SupabaseClient,
  userId: string,
  threadId: string,
  userMessage: string
) {
  return tool<ToolInput, ToolOutput>({
    description:
      "Saves a validated delivery draft to the database after the user has explicitly confirmed it. " +
      "MUST only be called when the user's current message is an unambiguous confirmation (yes, confirm, looks good, save it, etc.). " +
      "Requires a draft_id from a previous draft_delivery_from_chat call where ready_for_confirmation was true. " +
      "Runs order matching before inserting — early-pay lines allocated first, then oldest order. " +
      "Do NOT call this speculatively or before the user has confirmed the delivery summary.",
    inputSchema: jsonSchema<ToolInput>({
      type: "object",
      properties: {
        draft_id: {
          type: "string",
          description:
            "The draft_id returned by draft_delivery_from_chat when ready_for_confirmation was true. Required.",
        },
        confirmation_text: {
          type: "string",
          description:
            "The exact text from the user's current message confirming the delivery. " +
            "Must be an unambiguous approval — 'yes', 'confirm', 'save it', 'looks good', 'correct', 'go ahead'. " +
            "Do not pass vague responses like 'ok', 'maybe', or 'sure'.",
        },
      },
      required: ["draft_id", "confirmation_text"],
      additionalProperties: false,
    }),

    execute: async (input: ToolInput): Promise<ToolOutput> => {
      // ── 1. Confirmation guard — double-checked on both model text and raw message ──
      const confirmed =
        isConfirmation(input.confirmation_text) || isConfirmation(userMessage);

      if (!confirmed) {
        const out: ToolOutput = {
          success: false,
          delivery_ids: [],
          lines_saved: 0,
          unmatched_lines: 0,
          not_confirmed: true,
        };
        await logCall(serviceClient, threadId, userId, input, out, "not_confirmed", null);
        return out;
      }

      // ── 2. Load draft — userClient enforces RLS (user can only read own rows) ──
      const { data: draftRow, error: draftErr } = await userClient
        .from("agent_tool_calls")
        .select("input_json, output_json")
        .eq("id", input.draft_id)
        .eq("tool_name", "draft_delivery_from_chat")
        .single();

      if (draftErr || !draftRow) {
        const msg = draftErr?.message ?? "Draft not found";
        const out: ToolOutput = {
          success: false,
          delivery_ids: [],
          lines_saved: 0,
          unmatched_lines: 0,
          tool_error: true,
          tool_error_message: `Draft not found or does not belong to this user. ${msg}`,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      const draft = draftRow.output_json as StoredDraftOutput;
      const draftInput = draftRow.input_json as StoredDraftInput;
      const notes = draftInput.notes ?? null;

      // ── 3. Verify this is a delivery draft ────────────────────────────────
      if (draft.draft_type !== undefined && draft.draft_type !== "delivery") {
        const msg = "Draft is not a delivery draft — draft_type mismatch.";
        const out: ToolOutput = {
          success: false,
          delivery_ids: [],
          lines_saved: 0,
          unmatched_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      // ── 4. Verify draft is complete ────────────────────────────────────────
      if (draft.contract_version !== WRITE_CONTRACT || !draft.ready_for_confirmation) {
        const msg = "Draft is outdated or incomplete. Regenerate it with the current draft tool and ask the user to confirm the new summary.";
        const out: ToolOutput = {
          success: false,
          delivery_ids: [],
          lines_saved: 0,
          unmatched_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      // ── 5. Check for duplicate save — prevent re-saving the same draft ──────
      const { data: existingSave } = await serviceClient
        .from("agent_tool_calls")
        .select("id")
        .eq("tool_name", "save_confirmed_delivery")
        .eq("status", "success")
        .contains("input_json", { draft_id: input.draft_id })
        .limit(1);

      if (existingSave && existingSave.length > 0) {
        const msg = "This delivery draft has already been saved.";
        const out: ToolOutput = {
          success: false,
          delivery_ids: [],
          lines_saved: 0,
          unmatched_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      const customerId = draft.customer.resolved_customer_id;
      const deliveryDate = draft.delivery_date.resolved_date;
      const seasonYear = draft.season_year.resolved_season_year;

      if (!customerId || !deliveryDate || !seasonYear) {
        const msg = "Draft is missing required header fields (customer, date, or season).";
        const out: ToolOutput = {
          success: false,
          delivery_ids: [],
          lines_saved: 0,
          unmatched_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      // ── 6. Build save lines from resolved items ────────────────────────────
      const saveLines: SaveLine[] = [];

      for (const item of draft.items) {
        const productId = item.product.resolved_product_id;
        const treatmentId = item.treatment.resolved_treatment_id;
        const units = item.units_delivered.resolved_units;

        if (!productId || !treatmentId || !units) {
          const msg = "Draft contains unresolved line items — call draft_delivery_from_chat to resolve them first.";
          const out: ToolOutput = {
            success: false,
            delivery_ids: [],
            lines_saved: 0,
            unmatched_lines: 0,
            tool_error: true,
            tool_error_message: msg,
          };
          await logCall(serviceClient, threadId, userId, input, out, "error", msg);
          return out;
        }

        const displayPkg = item.package_type.resolved_package_type ?? "Bag";
        const packageType =
          displayPkg.toLowerCase() === "seedpak" ? "tote" : "bag";

        saveLines.push({ product_id: productId, treatment_id: treatmentId,  package_type: packageType, units });
      }

      // ── 7. Order matching ──────────────────────────────────────────────────
      let result;
      try {
        result = await writeTransaction(userClient, "movement", {
          kind: "deliveries",
          header: { customer_id: customerId, delivery_date: deliveryDate, season_year: seasonYear, notes },
          lines: saveLines.map(({ units, ...line }) => ({ ...line, units_delivered: units })),
        }, input.draft_id);
      } catch (err) {
        const msg = err instanceof Error ? err.message : "Save failed";
        const out: ToolOutput = { success: false, delivery_ids: [], lines_saved: 0, unmatched_lines: 0, tool_error: true, tool_error_message: msg };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }
      const deliveryIds = result.ids!;
      const out: ToolOutput = {
        success: true,
        delivery_ids: deliveryIds,
        lines_saved: result.ids!.length,
        unmatched_lines: result.unmatched_lines ?? 0,
      };
      await logCall(serviceClient, threadId, userId, input, out, "success", null);
      return out;
    },
  });
}
