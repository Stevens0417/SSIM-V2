# Seed size removal: impact and decisions

Discovery: 2026-12-04 (Toronto). Repository `Stevens0417/SSIM-V2`, main baseline `45e316f05da6e741eaae9deb3b2bb2fd65d28add`. Clean checkout; no AGENTS.md. Branch `codex/remove-seed-size`. Next 14.1, React 18.2, TypeScript 5.9, Vitest 3.2.4.

Production `StevensSeedsIMV2` (`qbjxelxzcamsnghqyxbi`) was inspected read-only. Catalog snapshot is schema/security metadata only in `supabase/seed-size-removal/production-schema-before.json`. No Edge Functions. Nine recorded migrations versus 38 repository SQL files; use the authoritative catalog bootstrap for synthetic testing, not a fabricated remote migration history.

## Impact

Eight tables contain size/default columns. Six corn validation triggers reject blank sizes. Twenty-five views expose size and inventory wide depends on detail; refresh routine incorrectly generates MAX physical stock. Affected code spans manual pages/components/print, services, chat lookups/drafts/saves/conversion and the guarded SQL schema. Existing import boundary is manual/API agent transaction entry; no new extraction pipeline is introduced.

Order edit deletes/reinserts items; Bayer edit deletes/reinserts receipts; manual return/replant attaches a whole input to the first allocation; conversion inserts deliveries before changing staging status. These must become transactional and retain stable IDs.

## Business grains

Receipt: shipment ID + product ID + treatment ID + normalized bag/tote. Year-end: owner + season + product + treatment + package. Inventory: owner + product + treatment + package, cumulative across seasons. Orders remain distinct and fulfillment follows order_item_id. Customer reports retain owner/season/customer/product/treatment/package/early-pay. Product IDs, not names or traits, define identity.

## Preservation and rollout

Use an enforced maintenance cutover. A database write gate rejects legacy writers; all supported new writes carry the v1 contract through bounded SECURITY INVOKER RPCs. Migration/admin bypass is limited to actual admin sessions. Freeze precedes contract migration and remains until validation and the new application release are approved. Old cached drafts require regeneration and confirmation under v1. Old print JSON tolerates extra fields but never displays them.

Private archive stores each original size (including NULL), complete source receipt/year-end rows, deterministic survivor mappings, catalog definitions and conservation controls. No ordinary role receives archive access. Consolidation uses signed SUM and earliest created_at + ID survivor. All verified only stays verified if metadata describes the same event; otherwise require reverification and retain every original actor/time privately. Changed received quantity clears verification; unchanged facts retain provenance.

## Allocation and transactions

The database is authoritative for allocation shared by manual/chat. Owner/customer/season/product/treatment/package eligibility; early-pay first, then oldest date/created_at/order ID/item ID. A transaction takes an owner/customer/season advisory lock, locks candidate items in ID order, and tracks balances across request lines. Uncovered units remain explicitly unlinked. Returns use linked delivered + replanted - returned balances, including fully delivered orders; no matching based solely on open demand. Explicit source references must agree at every dimension. Replants use outgoing remaining balance and retain original movement links.

Order edits update retained IDs, reject malformed missing IDs for replacement, reject deletion/reidentification of linked lines and reductions below settled fulfillment. Header and item writes are one transaction. Shipment edits retain IDs and clear verification only for changed facts. Conversion locks staging, creates one delivery event, and changes status atomically; replay returns the recorded result.

## Live relationship exception

Refreshed aggregate discovery found five linked deliveries with a package mismatch against their order item. All linked delivery owner/customer/season/product/treatment/order IDs agree; returns/replants have no checked linkage mismatches. These five historical rows and their links remain untouched. Saved fulfillment still counts by item ID. New returnable balances additionally filter the physical movement's package and other eligibility dimensions, so an old tote-to-bag link cannot become new bag returnable stock. Ordinary edits attempting to retain an inconsistent historical link fail safely for explicit reconciliation; this removal does not silently repair it.

## Verification updates

Receipt quantity/grain changes invalidate the affected year-end fact as well as the line's own verification. Shipment season changes invalidate both affected year-end seasons and per-line verification. Re-saving unchanged receipt facts does not clear verification. New year-end verification inserts record the actual authenticated actor/time; historical consolidation never assigns the migration operator as verifier.
