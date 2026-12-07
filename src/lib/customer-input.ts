export interface CustomerInput {
  customer_name: string;
  phone_number: string;
  address: string;
  city: string;
  province: string;
  postal_code: string;
  farm_name?: string;
  tsa_number?: string;
}

export const REQUIRED_CUSTOMER_FIELDS = {
  customer_name: "Customer name",
  phone_number: "Phone number",
  address: "Address",
  city: "City",
  province: "Province",
  postal_code: "Postal code",
} as const;

export type CustomerFieldErrors = Partial<Record<keyof CustomerInput, string>>;

export function validateCustomer(input: CustomerInput): CustomerFieldErrors {
  const errors: CustomerFieldErrors = {};
  for (const [field, label] of Object.entries(REQUIRED_CUSTOMER_FIELDS)) {
    if (!input[field as keyof CustomerInput]?.trim()) {
      errors[field as keyof CustomerInput] = `${label} is required`;
    }
  }
  return errors;
}

/** Explicit allowlist: callers cannot assign an ID, owner, or timestamps. */
export function customerWriteFields(input: CustomerInput) {
  const errors = validateCustomer(input);
  const firstError = Object.values(errors)[0];
  if (firstError) throw new Error(firstError);
  return {
    customer_name: input.customer_name.trim(),
    phone_number: input.phone_number.trim(),
    address: input.address.trim(),
    city: input.city.trim(),
    province: input.province.trim(),
    postal_code: input.postal_code.trim(),
    farm_name: input.farm_name?.trim() || null,
    tsa_number: input.tsa_number?.trim() || null,
  };
}
