const { fixture } = require('./fixtures.cjs');
function ordinary(count) {
 const data=fixture(count);
 data.items=data.items.map(item=>({...item,product:'DKC 100-01',units:55,chu:3025,printSeedSize:'AR2',packageType:'Bag',treatment:'DIAMIDE',seedTrait:'VT4PRO',retailPricePerUnit:443,retailLineTotal:24365,finalLineTotal:24365,pricePerUnitAfterPrograms:443,lineTotal:24365}));
 data.brandGrowerPct=0;data.earlyPayPct=0;
 data.totals={totalUnits:count*55,subtotalBeforeDiscounts:count*24365,brandGrowerDiscountTotal:0,toteBulkDiscountTotal:0,subtotalAfterDiscountsBeforeEarlyPay:count*24365,earlyPayDiscountTotal:0,totalAfterAllDiscounts:count*24365};
 return data;
}
module.exports={cases:{one:ordinary(1),two:ordinary(2),eight:ordinary(8),'eight-wrapped':fixture(8),nine:fixture(9),large:fixture(48)}};
