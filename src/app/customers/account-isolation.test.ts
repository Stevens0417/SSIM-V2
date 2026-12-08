import React from "react";
import { createRoot, type Root } from "react-dom/client";
import { act } from "react-dom/test-utils";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import CustomersPage from "./page";

const auth = vi.hoisted(() => ({ user: { id: "A" } as { id: string } | null, loading: false }));
const service = vi.hoisted(() => ({ fetchCustomers: vi.fn(), insertCustomer: vi.fn(), updateCustomer: vi.fn(), deleteCustomer: vi.fn() }));
vi.mock("@/components/auth/AuthProvider", () => ({ useAuth: () => auth }));
vi.mock("@/services/customer.service", () => service);

const customer = (owner: string) => ({ id: owner, customer_name: `${owner} Private Farm`, farm_name: `${owner} private details`, phone_number: "555-0100", address: "1 Synthetic Lane", city: "Testville", province: "ON", postal_code: "K0A 0A0", tsa_number: "TEST" });
function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>(done => { resolve = done; });
  return { promise, resolve };
}
let root: Root, container: HTMLDivElement;
async function render() { await act(async () => { root.render(React.createElement(CustomersPage)); }); }
function button(text: string) {
  const result = [...container.querySelectorAll("button")].find(button => button.textContent === text);
  if (!result) throw new Error("Missing test control: " + text);
  return result;
}
beforeEach(() => {
  vi.clearAllMocks();
  auth.user = { id: "A" }; auth.loading = false;
  container = document.createElement("div"); document.body.append(container);
  root = createRoot(container);
  vi.stubGlobal("IS_REACT_ACT_ENVIRONMENT", true);
});
afterEach(async () => { await act(async () => root.unmount()); container.remove(); vi.unstubAllGlobals(); });

describe("customer account boundary", () => {
  it("waits for authentication and hides all data without a session", async () => {
    auth.loading = true; await render(); expect(service.fetchCustomers).not.toHaveBeenCalled();
    auth.loading = false; auth.user = null; await render();
    expect(container.textContent).toBe(""); expect(service.fetchCustomers).not.toHaveBeenCalled();
  });

  it("discards the old list and edit form before B's read completes", async () => {
    service.fetchCustomers.mockResolvedValueOnce([customer("A")]); await render();
    await act(async () => button("Edit").click());
    expect(container.querySelector<HTMLInputElement>("#customer-customer_name")?.value).toBe("A Private Farm");
    const pending = deferred<ReturnType<typeof customer>[]>();
    service.fetchCustomers.mockReturnValueOnce(pending.promise);
    auth.user = { id: "B" }; await render();
    expect(container.textContent).not.toContain("A Private Farm");
    expect(container.querySelector("#customer-customer_name")).toBeNull();
    await act(async () => pending.resolve([customer("B")]));
    expect(container.textContent).toContain("B Private Farm");
  });

  it("ignores an A list response delivered after B's list", async () => {
    const a = deferred<ReturnType<typeof customer>[]>();
    service.fetchCustomers.mockReturnValueOnce(a.promise).mockResolvedValueOnce([customer("B")]);
    await render(); auth.user = { id: "B" }; await render();
    await act(async () => a.resolve([customer("A")]));
    expect(container.textContent).toContain("B Private Farm");
    expect(container.textContent).not.toContain("A Private Farm");
  });

  it.each(["update", "delete"] as const)("ignores a late A %s response and status message", async operation => {
    service.fetchCustomers.mockResolvedValueOnce([customer("A")]).mockResolvedValueOnce([customer("B")]);
    const pending = deferred<void>();
    service.updateCustomer.mockReturnValue(pending.promise); service.deleteCustomer.mockReturnValue(pending.promise);
    vi.spyOn(window, "confirm").mockReturnValue(true);
    await render();
    if (operation === "update") {
      await act(async () => button("Edit").click());
      await act(async () => button("Save Changes").click());
    } else await act(async () => button("Delete").click());
    auth.user = { id: "B" }; await render();
    await act(async () => pending.resolve());
    expect(container.textContent).toContain("B Private Farm");
    expect(container.textContent).not.toContain("A Private Farm");
    expect(container.textContent).not.toMatch(/updated\.|deleted\./);
    expect(service.fetchCustomers).toHaveBeenCalledTimes(2);
    vi.restoreAllMocks();
  });
});
