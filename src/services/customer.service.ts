import { getSupabaseBrowserClient } from "@/lib/supabase/browserClient";
import { customerWriteFields, type CustomerInput } from "@/lib/customer-input";

const UNAVAILABLE = "Customer not found or unavailable";

export interface CustomerOption {
  id: string;
  customer_name: string;
  farm_name: string | null;
  phone_number: string | null;
  address: string | null;
  city: string | null;
  province: string | null;
  postal_code: string | null;
  tsa_number: string | null;
}

export async function fetchCustomers(): Promise<CustomerOption[]> {
  const sb = getSupabaseBrowserClient();
  const { data, error } = await sb
    .from("customers")
    .select("id, customer_name, farm_name, phone_number, address, city, province, postal_code, tsa_number")
    .order("customer_name", { ascending: true });

  if (error) throw new Error(error.message || "Failed to load customers");
  return (data ?? []) as CustomerOption[];
}

export type InsertCustomerPayload = CustomerInput;

export interface InsertedCustomer {
  id: string;
  customer_name: string;
}

export async function insertCustomer(
  payload: InsertCustomerPayload
): Promise<InsertedCustomer> {
  const sb = getSupabaseBrowserClient();

  const row = customerWriteFields(payload);

  const { data, error } = await sb
    .from("customers")
    .insert(row)
    .select("id, customer_name")
    .single();

  if (error) {
    if (
      error.code === "23505" ||
      error.message?.toLowerCase().includes("unique") ||
      error.message?.toLowerCase().includes("duplicate")
    ) {
      throw new Error("Customer name already exists");
    }
    throw new Error(error.message || "Failed to save customer");
  }

  return data as InsertedCustomer;
}

export type UpdateCustomerPayload = CustomerInput;

export async function updateCustomer(
  id: string,
  payload: UpdateCustomerPayload
): Promise<void> {
  const sb = getSupabaseBrowserClient();

  const row = customerWriteFields(payload);

  const { data, error } = await sb.from("customers").update(row).eq("id", id).select("id").maybeSingle();

  if (error) {
    if (
      error.code === "23505" ||
      error.message?.toLowerCase().includes("unique") ||
      error.message?.toLowerCase().includes("duplicate")
    ) {
      throw new Error("Customer name already exists");
    }
    throw new Error(error.message || "Failed to update customer");
  }
  if (!data) throw new Error(UNAVAILABLE);
}

export async function deleteCustomer(id: string): Promise<void> {
  const sb = getSupabaseBrowserClient();

  const { data, error } = await sb.from("customers").delete().eq("id", id).select("id").maybeSingle();

  if (error) {
    if (
      error.code === "23503" ||
      error.message?.toLowerCase().includes("foreign key") ||
      error.message?.toLowerCase().includes("violates")
    ) {
      throw new Error(
        "Cannot delete this customer because it has linked business records. Existing history must be retained."
      );
    }
    throw new Error(error.message || "Failed to delete customer");
  }
  if (!data) throw new Error(UNAVAILABLE);
}
