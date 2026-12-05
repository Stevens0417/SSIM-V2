import { WRITE_CONTRACT, writeTransaction } from "@/lib/transactions";
import { tool, jsonSchema } from "ai";
import type { SupabaseClient } from "@supabase/supabase-js";

// ─── Confirmation guard ───────────────────────────────────────────────────────

const CONFIRM_PATTERNS = [
  /\byes\b/i,
  /\bconfirm\b/i,
  /\bsave it\b/i,
  /\bsave replant\b/i,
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
  replant_ids: string[];
  lines_saved: number;
  unlinked_lines: number;
  not_confirmed?: boolean;
  tool_error?: boolean;
  tool_error_message?: string;
}

// Shape of a resolved item stored in agent_tool_calls.output_json by draft_replant_from_chat
interface StoredResolvedItem {
  product: { resolved_product_id: string | null; status: string };
  treatment: { resolved_treatment_id: string | null; status: string };

  package_type: { resolved_package_type: string | null; status: string };
  units_replanted: { resolved_units: number | null; status: string };
}

// Shape of the full draft output stored in agent_tool_calls.output_json
interface StoredDraftOutput {
  contract_version?: string;
  draft_type?: string;
  ready_for_confirmation: boolean;
  customer: { resolved_customer_id: string | null; status: string };
  replant_date: { resolved_date: string | null; status: string };
  season_year: { resolved_season_year: number | null; status: string };
  items: StoredResolvedItem[];
}

interface StoredDraftInput {
  notes?: string;
}

// ─── Server-side order matching ───────────────────────────────────────────────
// Same FIFO allocation logic as deliveries: early-pay first, then oldest order.
// Replants are linked to open order items the same way deliveries are.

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
    tool_name: "save_confirmed_replant",
    input_json: input,
    output_json: output,
    status,
    error_message: errorMessage,
  });
}

// ─── Tool factory ─────────────────────────────────────────────────────────────

export function makeSaveConfirmedReplantTool(
  userClient: SupabaseClient,
  serviceClient: SupabaseClient,
  userId: string,
  threadId: string,
  userMessage: string
) {
  return tool<ToolInput, ToolOutput>({
    description:
      "Saves a validated replant draft to the database after the user has explicitly confirmed it. " +
      "MUST only be called when the user's current message is an unambiguous confirmation (yes, confirm, looks good, save it, etc.). " +
      "Requires a draft_id from a previous draft_replant_from_chat call where ready_for_confirmation was true. " +
      "Runs order matching before inserting — early-pay lines first, then oldest order. " +
      "Do NOT call this speculatively or before the user has confirmed the replant summary.",
    inputSchema: jsonSchema<ToolInput>({
      type: "object",
      properties: {
        draft_id: {
          type: "string",
          description:
            "The draft_id returned by draft_replant_from_chat when ready_for_confirmation was true. Required.",
        },
        confirmation_text: {
          type: "string",
          description:
            "The exact text from the user's current message confirming the replant. " +
            "Must be an unambiguous approval — 'yes', 'confirm', 'save it', 'looks good', 'correct', 'go ahead'. " +
            "Do not pass vague responses like 'ok', 'maybe', or 'sure'.",
        },
      },
      required: ["draft_id", "confirmation_text"],
      additionalProperties: false,
    }),

    execute: async (input: ToolInput): Promise<ToolOutput> => {
      // ── 1. Confirmation guard — checked on both model text and raw user message ──
      const confirmed =
        isConfirmation(input.confirmation_text) || isConfirmation(userMessage);

      if (!confirmed) {
        const out: ToolOutput = {
          success: false,
          replant_ids: [],
          lines_saved: 0,
          unlinked_lines: 0,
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
        .eq("tool_name", "draft_replant_from_chat")
        .single();

      if (draftErr || !draftRow) {
        const msg = draftErr?.message ?? "Draft not found";
        const out: ToolOutput = {
          success: false,
          replant_ids: [],
          lines_saved: 0,
          unlinked_lines: 0,
          tool_error: true,
          tool_error_message: `Replant draft not found or does not belong to this user. ${msg}`,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      const draft = draftRow.output_json as StoredDraftOutput;
      const draftInput = draftRow.input_json as StoredDraftInput;
      const notes = draftInput.notes ?? null;

      // ── 3. Verify this is a replant draft and it is complete ──────────────────
      if (draft.draft_type !== "replant") {
        const msg = "Draft is not a replant draft — draft_type mismatch.";
        const out: ToolOutput = {
          success: false,
          replant_ids: [],
          lines_saved: 0,
          unlinked_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      if (draft.contract_version !== WRITE_CONTRACT || !draft.ready_for_confirmation) {
        const msg = "Replant draft is not ready for confirmation — missing or invalid fields.";
        const out: ToolOutput = {
          success: false,
          replant_ids: [],
          lines_saved: 0,
          unlinked_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      // ── 4. Check for duplicate save — prevent re-saving the same draft ────────
      const { data: existingSave } = await serviceClient
        .from("agent_tool_calls")
        .select("id")
        .eq("tool_name", "save_confirmed_replant")
        .eq("status", "success")
        .contains("input_json", { draft_id: input.draft_id })
        .limit(1);

      if (existingSave && existingSave.length > 0) {
        const msg = "This replant draft has already been saved.";
        const out: ToolOutput = {
          success: false,
          replant_ids: [],
          lines_saved: 0,
          unlinked_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      const customerId = draft.customer.resolved_customer_id;
      const replantDate = draft.replant_date.resolved_date;
      const seasonYear = draft.season_year.resolved_season_year;

      if (!customerId || !replantDate || !seasonYear) {
        const msg = "Replant draft is missing required header fields (customer, date, or season).";
        const out: ToolOutput = {
          success: false,
          replant_ids: [],
          lines_saved: 0,
          unlinked_lines: 0,
          tool_error: true,
          tool_error_message: msg,
        };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }

      // ── 5. Build save lines from resolved items ───────────────────────────────
      interface SaveLineWithMeta extends SaveLine {
        product_id: string;
        treatment_id: string;

        package_type: string;
        units: number;
      }

      const saveLines: SaveLineWithMeta[] = [];

      for (const item of draft.items) {
        const productId = item.product.resolved_product_id;
        const treatmentId = item.treatment.resolved_treatment_id;
        const units = item.units_replanted.resolved_units;

        if (!productId || !treatmentId || !units) {
          const msg = "Replant draft contains unresolved line items — call draft_replant_from_chat to resolve them first.";
          const out: ToolOutput = {
            success: false,
            replant_ids: [],
            lines_saved: 0,
            unlinked_lines: 0,
            tool_error: true,
            tool_error_message: msg,
          };
          await logCall(serviceClient, threadId, userId, input, out, "error", msg);
          return out;
        }

        const displayPkg = item.package_type.resolved_package_type ?? "Bag";
        const packageType = displayPkg.toLowerCase() === "seedpak" ? "tote" : "bag";

        saveLines.push({ product_id: productId, treatment_id: treatmentId,  package_type: packageType, units });
      }

      // ── 6. Order matching ─────────────────────────────────────────────────────
      let result;
      try {
        result = await writeTransaction(userClient, "movement", {
          kind: "replants",
          header: { customer_id: customerId, replant_date: replantDate, season_year: seasonYear, notes },
          lines: saveLines.map(({ units, ...line }) => ({ ...line, units_replanted: units })),
        }, input.draft_id);
      } catch (err) {
        const msg = err instanceof Error ? err.message : "Save failed";
        const out: ToolOutput = { success: false, replant_ids: [], lines_saved: 0, unlinked_lines: 0, tool_error: true, tool_error_message: msg };
        await logCall(serviceClient, threadId, userId, input, out, "error", msg);
        return out;
      }
      const replantIds = result.ids!;
      const out: ToolOutput = {
        success: true,
        replant_ids: replantIds,
        lines_saved: result.ids!.length,
        unlinked_lines: result.unmatched_lines ?? 0,
      };
      await logCall(serviceClient, threadId, userId, input, out, "success", null);
      return out;
    },
  });
}
