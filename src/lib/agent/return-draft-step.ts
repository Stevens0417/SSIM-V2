// Explicit return-draft requests must validate against the user's catalog before
// the model can display a confirmation. This only selects a draft tool, never a save.
export function returnDraftStep(content: string, stepNumber: number) {
  if (stepNumber !== 0) return undefined;
  // Leave questions, quotations and negative instructions to normal conversation.
  if (/\b(?:not|never|don't|do not|without|stop|cancel)\b[^.!?\n]*\bdraft\b/i.test(content)) return undefined;
  const request = /(?:^|[.!?\n]\s*)(?:please\s+)?(?:draft|prepare|create)\s+(?:a\s+|the\s+)?return\b/i;
  if (!request.test(content)) return undefined;
  return {
    toolChoice: { type: "tool" as const, toolName: "draft_return_from_chat" as const },
  };
}
