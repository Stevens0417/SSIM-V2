# Order print blank-grid fill validation

Validated December 6, 2026 against main `9e2506a49c77f1785b07492e8c90bd46b6b7d52a`.

The fixed Order Items box previously outlasted its eight item/blank rows. The component now measures the available height after fonts and images settle, adds ten-cell blank rows before TOTAL, and distributes the remainder near the existing 18px row height. Resize/media changes trigger a bounded animation-frame measurement; `beforeprint` can synchronously settle an outstanding adjustment. Both toolbar and automatic printing wait for readiness. Orders over eight items retain their existing flowing layout without filler. Exceptionally tall actual content can also flow instead of being clipped.

Only print layout/readiness and its evidence helpers changed. Header labels/widths/alignment, real cell formatting, financial arithmetic, seed-size serialization and save paths are unchanged. No database objects or business records were changed.

## Controlled print/PDF checks

Before changing production source, captured all six fixtures using the actual component/CSS. The harness now hydrates that same component to exercise its layout effect. All service/image/font replies used by the local checks are synthetic or local files.

Letter portrait, existing half-inch margins, scale 1:

| Fixture | Pages before → after | Blank rows before → after | TOTAL-to-box-bottom gap after |
| --- | --- | --- | --- |
| One ordinary item | 1 → 1 | 7 → 13 | 1.08px |
| Two ordinary items | 1 → 1 | 6 → 12 | 1.13px |
| Eight ordinary items | 1 → 1 | 0 → 7 | 1.02px |
| Eight wrapped/large-currency items | 1 → 1 | 0 → 2 | 1.00px |
| Nine items | 1 → 1 | 0 → 0 | Existing flowing layout |
| 48 items | 3 → 3 | 0 → 0 | Existing flowing layout |

Ordinary fixture: DKC 100-01, 55.00 units, CHU 3,025, AR2, Bag, DIAMIDE, VT4PRO, $443.00 retail, $24,365.00 gross and $443.00 net/unit. Wrapped cases retain the earlier fixed fixture and financial values.

Assertions passed:

- All single-page outer rectangles (page, items, header, grower, discounts, comments, signatures) changed by **0px**.
- Blank rows have ten cells aligned with header columns, approximately 17.92–19.05px high. Actual item row heights changed at most 0.5px from the relocated collapsed TOTAL border.
- No horizontally clipped cells. PDF text/values match the corresponding baseline after whitespace normalization; every actual item is retained.
- Single-page PDFs remain one page. Nine/48-item cases gain no pages or blank rows. The 48-item PDF repeats its headers and retains TOTAL, discounts, comments and signatures.
- Screen and print-media page dimensions match. Screenshots and rendered PDF pages were visually inspected, including the old empty strip, ordinary/eight/wrapped grids and multi-page continuation/trailing sections.
- Existing 1/8/24/48 fixture checks still pass against the original saved rectangle golden file. The original fixture file and financial expectations were not edited.

Evidence retained outside the repository at `/workspace/order-print-fill/`: `before/` and `after/` contain full-page PNGs, Letter PDFs, extracted text and `measurements.json`; `after/*-screen.png` are screen previews. `regression/after/` holds the original fixture regression output; `ui/` holds the controlled browser result and historical-order print.

## Workflow regression and reproduction

The controlled local browser suite verifies desktop/mobile entry, unsaved draft printing, automatic/manual printing, metadata fallback/races/retry, seed-size retention/reset and unchanged outbound update payloads/stored prices. Its first print holds the logo while a test font loads: automatic printing remains at zero and manual Print stays disabled beyond the previous 400ms timer. Both print paths then capture ready layout, loaded assets and a footer gap within 2px. Browser print calls are instrumented in this local suite; actual Chromium PDF generation is covered separately above.

```sh
ORDER_PRINT_FILL=1 ORDER_PRINT_ARTIFACTS=/workspace/order-print-fill node scripts/order-print/render.cjs after
ORDER_PRINT_ARTIFACTS=/workspace/order-print-fill/regression node scripts/order-print/render.cjs after
```

For UI reproduction, run Next on port 3000 with `NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:55435` and `NEXT_PUBLIC_SUPABASE_ANON_KEY=synthetic-local-test-key`, then run `ORDER_PRINT_ARTIFACTS=/workspace/order-print-fill/ui node scripts/order-print/browser.cjs`. The browser script starts/stops its own fake Auth/catalog/RPC server on 55435 and blocks nonlocal requests. It requires Chromium, Playwright, the existing esbuild package and the local Open Sans font used only for its readiness probe. PDF checks also require `pdfinfo` and `pdftotext`.

Existing validation: 104 unit tests, lint, TypeScript and the production build passed. Production identity and signed-in draft-print results are recorded separately after deployment. No physical-printer checks are claimed.
