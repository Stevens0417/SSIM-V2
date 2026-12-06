# Order entry and customer print fields

Base: main `bc40a329f2022b40cc09ab95c637403a2ce4815f`. No AGENTS.md was present. Scope is the optional browser-only order Seed Size input and customer print item table. No database objects, migrations, archives, production business rows or existing link mismatches were changed.

## Behavior

`printSeedSize` belongs to the stable UI line. Desktop and mobile inputs share that state. It survives recalculation and a successful save in the open form, clears on product change/new form/reopening a saved order, and transfers only through the existing `ssim-print-data` browser sessionStorage payload. Blank is valid for every product. It is absent from both insert and update RPC payloads, including the request-ledger payload/fingerprint. The page retains its explicit DTO mapping, and the service now applies a second small field allowlist before `ssim_write_v1`. Financial formulas, saved financial fingerprints, item IDs and transaction retry behavior are unchanged.

Print columns: Product; Quantity; CHU; Seed Size; Package Type; Seed Treat.; Seed Trait; Price; Total Price; Price/Unit After All Programs. CHU/trait resolve by product ID from loaded pricing, with a deduplicated catalog read for missing products. Loading/error/retry and cancellation guards prevent stale fallback metadata from printing. Catalog reads cannot replace historical order prices. Integer/string CHU values normalize to a nullable number at the read boundary.

Total Price and its footer are gross retail × quantity, rounded using the existing line convention. Net/unit uses the stored final line total divided by units before display rounding. Program Discounts retains its existing calculations and geometry, with grouped currency formatting. Legacy print payloads remain supported; their old net `lineTotal` is never treated as gross.

The desktop entry table had eleven colgroup entries for ten headers. The new optional field uses that extra column, and all eleven headers/body cells/colgroup entries now align. Mobile order cards include the same optional field and line controls.

## Evidence

| Check | Result |
| --- | --- |
| Unit suite | 104 passed, including existing financial regressions and nine new print/RPC cases |
| Lint / TypeScript / production build | Passed |
| Controlled local browser | Four captured RPC saves/updates, fourteen UI scenarios; passed without database writes |
| Numeric fixture | Quantity `500.00`, retail `$433.00`, gross line/footer `$216,500.00`, net/unit `$358.57`, final Program Discounts `$179,283.65` |
| Metadata | Current pricing metadata, missing-pricing catalog fallback, historical price, null metadata, delayed stale response and failure/retry passed |
| State | Print before save; size retention after save; blank on reopen/reset; stable line after another row is removed; product reset; package retention; mobile input/printing passed |
| Actual serialization | Insert/update use the actual RPC client spy. Changing only size yields identical database payload JSON/fingerprint inputs and stored financials. No UI metadata reaches RPC |
| Print invocation | Actual local print route's automatic 400 ms print and manual Print button both invoked the test print shim; production behavior was not removed |
| Letter portrait, 100%, 0.5 inch margins | 1 and 8 lines: one page; 24 lines: two pages; 48 lines: three pages |
| Large-order PDF | Every item retained; header repeated on continuation; rows unsplit; footer and trailing sections intact; no clipped cells |
| Single-page geometry | For identical 1/8-line fixtures, page/items/header/grower/discounts/comments/signatures x/y/width/height deltas were all **0 CSS pixels** |

Before CSS edits, the original component/CSS was rendered with the fixed synthetic fixture and captured as full-page screenshots, PDFs and measurements. The baseline's existing item header/text clipping was observed; it is corrected entirely inside Order Items. All CSS outside that region remains unchanged. `baseline-layout.json` records the original section rectangles and fixture hash so future layout runs verify the same fixture. The global page typography/dimensions, outside section heights/margins/borders, logo, customer/date content, notes, signatures and print route remain unchanged.

Local evidence is retained at `/workspace/order-print-artifacts/`:

- `before/{1,8,24}-lines.{png,pdf}` and `before/measurements.json`.
- `after/{1,8,24,48}-lines.{png,pdf,txt}`, PDF page rasters, and `after/measurements.json`.
- `saved-order-print.{png,pdf}` from the actual local app/print route, `mobile-entry.png`, and `ui-results.json`.

All customer/product test information is synthetic. Browser integration uses a local fake Auth/catalog/RPC service with remote requests blocked; no real Supabase Auth or database save is claimed by that harness. No production signed-in business transaction was performed. Native print dialogs and physical printer output were not tested; the evidence is Chromium print-media/PDF rendering plus automatic/manual print invocation.

## Reproduce

Use installed dependencies, Chromium and Poppler (`pdfinfo`, `pdftotext`). No production credentials are needed.

```sh
npm test
npm run lint
npx tsc --noEmit
NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:55435 \
NEXT_PUBLIC_SUPABASE_ANON_KEY=synthetic-local-test-key npm run dev
# In another terminal, with localhost:55435 free:
node scripts/order-print/browser.cjs
node scripts/order-print/render.cjs after
```

Artifacts default to ignored `artifacts/order-print/`; set `ORDER_PRINT_ARTIFACTS=/workspace/order-print-artifacts` to reproduce the retained Cloud evidence. The browser script accepts no remote app target. Stop the dev server before `npm run build` to avoid concurrent Next output writes.

`vercel.json` disables automatic deployment only for `codex/order-print-display-fields`, allowing this review PR to be published within the requested no-deployment boundary. Other branches retain Vercel's default behavior. This work is for review and must not be merged or deployed as part of this task.
