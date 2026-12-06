import type { OrderItem } from "@/components/orders/OrderItemsTable";
import type { PrintItem } from "@/components/print/OrderPrintView";
import type { PricingOption } from "@/services/pricing.service";
import type { ProductPrintMetadata } from "@/services/products.service";
import { normalizeChu } from "@/services/pricing.service";

export function buildOrderPrintItems(items: OrderItem[], pricing: PricingOption[], fallback: ProductPrintMetadata[]): PrintItem[] {
  return items.map(item => {
    const product = pricing.find(p => p.product_id === item.productId);
    const catalog = fallback.find(p => p.id === item.productId);
    return {
      product: item.product || product?.product_name || catalog?.product_name || "",
      units: item.units,
      chu: normalizeChu(product ? product.chu : catalog?.chu),
      seedTrait: (product ? product.seed_trait : catalog?.seed_trait) ?? "",
      printSeedSize: item.printSeedSize,
      packageType: item.packageType,
      treatment: item.treatment,
      retailPricePerUnit: item.retailPricePerUnit,
      retailLineTotal: Math.round(item.retailPricePerUnit * item.units * 100) / 100,
      finalLineTotal: item.lineTotalAfterAllDiscounts,
      pricePerUnitAfterPrograms: item.units ? item.lineTotalAfterAllDiscounts / item.units : 0,
    };
  });
}
