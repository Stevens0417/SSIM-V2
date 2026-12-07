import { beforeEach, describe, expect, it, vi } from "vitest";
import { customerWriteFields, REQUIRED_CUSTOMER_FIELDS, validateCustomer } from "@/lib/customer-input";
import { deleteCustomer, insertCustomer, updateCustomer } from "../customer.service";

const { from, builder } = vi.hoisted(() => {
  const builder = {
    insert: vi.fn(), update: vi.fn(), delete: vi.fn(), eq: vi.fn(), select: vi.fn(),
    single: vi.fn(), maybeSingle: vi.fn(),
  };
  return { from: vi.fn(() => builder), builder };
});
vi.mock("@/lib/supabase/browserClient", () => ({ getSupabaseBrowserClient: () => ({ from }) }));

const input = { customer_name: " Synthetic Farm ", phone_number: " 555-0100 ", address: " 1 Test Lane ", city: " Testville ", province: " ON ", postal_code: " K0A 0A0 ", farm_name: " Farm ", tsa_number: " TEST " };

beforeEach(() => {
  vi.clearAllMocks();
  for (const name of ["insert", "update", "delete", "eq", "select"] as const) builder[name].mockReturnValue(builder);
  builder.single.mockResolvedValue({ data: { id: "owned", customer_name: "Synthetic Farm" }, error: null });
  builder.maybeSingle.mockResolvedValue({ data: { id: "owned" }, error: null });
});

describe("customer validation and write boundary", () => {
  it.each(Object.entries(REQUIRED_CUSTOMER_FIELDS))("requires %s before making a write", async (key, label) => {
    const invalid = { ...input, [key]: "  " };
    expect(validateCustomer(invalid)[key as keyof typeof input]).toBe(`${label} is required`);
    await expect(insertCustomer(invalid)).rejects.toThrow(`${label} is required`);
    await expect(updateCustomer("owned", invalid)).rejects.toThrow(`${label} is required`);
    expect(builder.insert).not.toHaveBeenCalled();
    expect(builder.update).not.toHaveBeenCalled();
  });

  it("trims values, clears optional fields and excludes crafted ownership/system fields", () => {
    const crafted = { ...input, farm_name: " ", tsa_number: "", user_id: "foreign", id: "foreign-id", created_at: "forged" };
    expect(customerWriteFields(crafted)).toEqual({ customer_name: "Synthetic Farm", phone_number: "555-0100", address: "1 Test Lane", city: "Testville", province: "ON", postal_code: "K0A 0A0", farm_name: null, tsa_number: null });
  });

  it.each([null, { id: "owned" }])("checks returning row for update and delete (%j)", async data => {
    builder.maybeSingle.mockResolvedValue({ data, error: null });
    for (const action of [() => updateCustomer("target", input), () => deleteCustomer("target")]) {
      if (data) await expect(action()).resolves.toBeUndefined();
      else await expect(action()).rejects.toThrow("Customer not found or unavailable");
    }
    expect(builder.select).toHaveBeenCalledWith("id");
  });

  it("gives hidden and nonexistent IDs the same result", async () => {
    builder.maybeSingle.mockResolvedValue({ data: null, error: null });
    for (const id of ["foreign", "nonexistent"]) {
      await expect(updateCustomer(id, input)).rejects.toThrow(/^Customer not found or unavailable$/);
      await expect(deleteCustomer(id)).rejects.toThrow(/^Customer not found or unavailable$/);
    }
  });

  it("retains friendly duplicate and linked-history messages", async () => {
    builder.single.mockResolvedValue({ data: null, error: { code: "23505" } });
    await expect(insertCustomer(input)).rejects.toThrow("Customer name already exists");
    builder.maybeSingle.mockResolvedValue({ data: null, error: { code: "23505" } });
    await expect(updateCustomer("owned", input)).rejects.toThrow("Customer name already exists");
    builder.maybeSingle.mockResolvedValue({ data: null, error: { code: "23503" } });
    await expect(deleteCustomer("linked")).rejects.toThrow("Existing history must be retained");
  });
});
