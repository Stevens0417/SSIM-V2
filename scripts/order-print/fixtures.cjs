const customer = { name: 'Synthetic Grower', farmName: 'Print Validation Farm', tsaNumber: 'SYNTHETIC', phone: '555-0100', address: '1 Test Lane', city: 'Testville', province: 'ON', postalCode: 'K0A 0A0' };
function fixture(count = 1) {
  const items = Array.from({ length: count }, (_, i) => ({ product: i % 2 ? 'DKB 25-17XF Soybean' : 'DKC 100-01', units: i ? 1250 : 500, chu: 3025, printSeedSize: i % 2 ? 'Medium round AR2' : 'AR2', seedTrait: 'Roundup Ready 2 Xtend', packageType: i % 2 ? 'Seedpak' : 'Bag', treatment: 'FUNGICIDE OPTIMIZE', retailPricePerUnit: 433, pricePerUnitAfterPrograms: 179283.65 / 500, finalLineTotal: i ? 448209.125 : 179283.65, lineTotal: i ? 448209.125 : 179283.65 }));
  const gross = items.reduce((s, x) => s + x.units * x.retailPricePerUnit, 0);
  const net = Math.round(items.reduce((s, x) => s + x.finalLineTotal, 0) * 100) / 100;
  return { orderDate: '2026-12-05', seasonYear: 2027, customer, notes: 'Synthetic print-layout validation. Existing section geometry must remain unchanged.', items, brandGrowerPct: 10, earlyPayPct: 8, totals: { totalUnits: items.reduce((s, x) => s + x.units, 0), subtotalBeforeDiscounts: gross, brandGrowerDiscountTotal: gross - net, toteBulkDiscountTotal: 0, subtotalAfterDiscountsBeforeEarlyPay: net, earlyPayDiscountTotal: 0, totalAfterAllDiscounts: net } };
}
module.exports = { fixture };
