export function fmtCurrency(value: number): string {
  return value.toLocaleString("en-CA", {
    style: "currency",
    currency: "CAD",
    minimumFractionDigits: 2,
  });
}

export function fmtPackageType(value: string | null | undefined): string {
  if (!value) return "Bag";
  if (value.toLowerCase() === "tote") return "Seedpak";
  return value.charAt(0).toUpperCase() + value.slice(1);
}

export function fmtDate(iso: string | null | undefined): string {
  if (!iso) return "—";
  // PostgreSQL date values are calendar dates, without a UTC time or offset.
  if (/^\d{4}-\d{2}-\d{2}$/.test(iso)) return iso;
  const date = new Date(iso);
  return isNaN(date.getTime()) ? iso : date.toLocaleDateString("en-CA");
}
