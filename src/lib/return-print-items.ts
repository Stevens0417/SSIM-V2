import type { ReturnPrintItem } from "@/components/print/ReturnPrintView";
import type { ReturnItem } from "@/components/returns/ReturnItemsTable";
import type { PricingOption } from "@/services/pricing.service";
import type { PackagingProduct } from "@/services/products.service";

export function buildReturnPrintItems(
  rows: Pick<ReturnItem, "productId" | "treatmentId" | "packageType" | "units">[],
  pricing: Pick<PricingOption, "product_id" | "treatment_id" | "product_name" | "treatment_name">[],
  packaging: Pick<PackagingProduct, "id" | "product_name">[],
  noTreatmentId: string | null
): ReturnPrintItem[] {
  return rows.map((row) => {
    const option = pricing.find(
      (item) => item.product_id === row.productId && item.treatment_id === row.treatmentId
    );
    const packagingProduct = packaging.find((item) => item.id === row.productId);
    return {
      product: option?.product_name ?? packagingProduct?.product_name ?? row.productId,
      treatment: option?.treatment_name ?? (
        packagingProduct && row.treatmentId === noTreatmentId ? "NO_TREATMENT" : row.treatmentId
      ),
      packageType: row.packageType,
      units: row.units,
    };
  });
}
