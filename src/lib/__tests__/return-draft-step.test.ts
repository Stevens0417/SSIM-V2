import { describe, expect, it } from "vitest";
import { returnDraftStep } from "../agent/return-draft-step";

describe("explicit AI return drafting", () => {
  it.each([
    "Draft a return of 1 unit of corn. Show the draft first; do not save yet.",
    "Please prepare a return for this customer.",
    "Validation run H2. Draft a return of 1 unit, Bag, for this customer.",
  ])("requires catalog validation before responding to %s", (request) => {
    expect(returnDraftStep(request, 0)?.toolChoice).toEqual({
      type: "tool", toolName: "draft_return_from_chat",
    });
    // The next step can explain validation errors or ask for confirmation;
    // it must not be forced into repeatedly creating drafts.
    expect(returnDraftStep(request, 1)).toBeUndefined();
  });

  it.each([
    "Do not draft a return.", "Never prepare a return.",
    "Can you explain how to draft a return?", "What is the return policy?",
    "Yes, confirm and save this return draft.",
    "Draft a delivery of 2 units.", 'The customer said "draft a return".',
  ])("does not force a draft for %s", (message) => {
    expect(returnDraftStep(message, 0)).toBeUndefined();
  });
});
