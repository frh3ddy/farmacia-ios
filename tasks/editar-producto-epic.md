# S38 Editar producto (#21) — epic

Status: **approved by Fredy 2026-12-02 (D1–D9)**. Building slices 1–2 on `feature/editar-producto`.

Board: farmacia-design `boards/Editar.dc.html` (canvas v292, 2310e3c). It is not synced into `docs/design/` yet
(design session: add it to `sync-ios.json` after Fredy's OK). API: farmacia-ops `tasks/inventory-handoff.md`, #21
entries 2026-11-28 → 2026-12-02.

## What the API has today (farmacia-ops)

| Piece | Route | State |
|---|---|---|
| Edit | `PATCH /products/:id` `{ name?, description?, categoryId?, sku?, gtin?, useGeneratedName? }` | **live** (c099483) |
| Categories | `GET /products/categories` (flat, `parentId` → category/subcategory) | live |
| Archive | `POST /products/:id/archive` · `/unarchive` · `GET /products?filter=archived` | **live** (8e62342) |
| Barcodes | `GET/PUT /products/:id/barcodes`; GET gives `{ code, since }` (retired + `retiredAt`) | shape agreed, **not built** |
| New category | `POST /products/categories { name, parentId? }` (409 same name) | shape agreed, built with barcodes |
| Code on another product | scan `GET /products?search=<code>&exact=true` + `GET /products/:id/stock` | live (all code kinds once barcodes ship) |
| Merge | `POST /products/:id/merge` `{ intoProductId }` + `GET /products/:id/merge-preview?into=` | shape agreed, **not built** |

All owner only, Spanish errors, Square first (a Square failure changes nothing: 502). PATCH: `''` clears description,
category, SKU and barcode; `null` is a 400; 409 `SKU_TAKEN` `{ productId, productName }`; `useGeneratedName` (medications
only) can't go with `name`. An edit stamps the product, so `/products/sync` picks it up (no app work). Archived products
arrive in `/products/sync` `removedIds`.

## The board leads (Fredy, 2026-12-02)

The app follows `boards/Editar.dc.html`. Board gaps went to ops (farmacia-ops handoff, 2026-12-02 "Editar board (S38,
canvas v292) gaps"): new category, "desde" dates, the taken-code lookup and the merge preview are agreed; Deshacer stays
out (Fredy, 2026-12-01: merge has no undo). Two need Fredy (ops is asking him too):

- **D1 Name (Fredy, 2026-12-02): both.** Whole-name editing stays (plus "Usar nombre generado" for medications), and
  build-from-parts is added for products that have the parts. Ops shape (planned): `nameMode` WHOLE | PARTS, `baseName`
  + `nameIncludes { brand, size, sterile, pieces }`; `name` always holds the result; existing products start WHOLE.
- **D2 Información del producto (Fredy, 2026-12-02): non-medication fields only:** marca (laboratorio), medida,
  estéril, piezas. Medication data stays as created.
- Ops order: barcodes (+ "desde", + new category) → merge (+ preview) → product info + name from parts. Exact shapes are
  posted before each slice is built.

Proposed, as drawn unless noted:
- **D3 Categoría:** pickers from `GET /products/categories`, with "+ Nueva categoría/subcategoría" once ops ships it;
  the board's note when the category changes.
- **D4 Precio y costo, Pausar venta, Square line:** rows as drawn; precio opens the existing Editar precio; costo
  read-only ("se corrige desde su recepción").
- **D5 Códigos:** principal / adicional / ya no llega with "Desde …", Hacer principal / Ya no llega / Quitar, "Agregar
  código · nueva presentación" with scan, "Es la nueva presentación" on by default.
- **D6 Merge:** started from "Este código ya es de otro producto" (as drawn). The sheet shows the preview; no Deshacer
  on the toast, and the sheet says "No se puede deshacer."
- **D7 Archive:** "Archivar producto" as drawn, with a confirm; with stock, the API's refusal. Archived products: an
  "Archivados" chip in Productos (owner only) with "Desarchivar" (not on the board; ask design).
- **D8 Who:** owner only; "Editar" in the detail toolbar. Other roles keep "Editar precio".
- **D9 Order:** slice 1 Editar (name as today until D1/D2 land, categoría, SKU, código principal, descripción, precio,
  pausar) + slice 2 archive, both on live APIs. Slice 3 codes + new category, slice 4 merge, after ops builds them.
  Slice 5 Información del producto + name from parts (a WHOLE/PARTS switch), after ops builds it.

## Slices and steps (TDD; logic in FarmaciaKit)

### Slice 1 — Editar (live API)
1. `ProductEditDraft` (FarmaciaKit): starts from the product; `body` sends only changed fields, `''` to clear, never
   `null`; `name` and `useGeneratedName` never together; `canSave` (dirty, name not blank, SKU/GTIN valid: 8/12/13/14
   digits, `0`+13 → 13); Guardar off when nothing changed.
2. `CategoryTree` (FarmaciaKit): flat list → categories with subcategories; current selection from `categoryId`.
3. Errors: `SKU_TAKEN` reads "Ese SKU ya es de «{productName}»" (by code, via `NetworkError.refused`); 400/404/502 show
   the API's Spanish.
4. API client + endpoint (`updateProduct`, `productCategories`); request/response models.
5. `EditProductView` + view model (owner only), opened from the detail toolbar; on save, update the detail and the
   product cache entry; "Usar nombre generado" for medications.
6. Smoke: owner edits name, categoría, SKU (taken → message), description clear; a medication's generated name.

### Slice 2 — Archive (live)
Archive/unarchive calls, the stock refusal, the "Archivados" chip, removal from the local cache via `removedIds`.

### As built (slices 1–2, `feature/editar-producto`, not smoked yet)

- ✅ `ProductEditDraft` (b2f2fd2): only changed fields, trimmed; `''` clears, nil fields are left out (never `null`);
  `useGeneratedName` replaces `name`; code 8/12/13/14 digits, `0`+13 → 13 (also when comparing with the current
  code); `canSave` = dirty, name not blank (unless generated), code valid. 11 tests.
- ✅ `CategoryTree` + `ProductCategory` / `ProductCategoriesResponse` (55ac66b): `{ categories }` → top level in the
  API's order, subcategories by `parentId`; a parent missing from the list → top level; `selection(for:)`. 5 tests.
- ✅ Errors (c0c5cb5): `SKU_TAKEN` joins `NetworkError.refusalCodes`; `Refusal` and `APIErrorResponse` carry
  `productName`; `ProductEditDraft.message(for:)` → "Ese SKU ya es de «…»." by code, otherwise the API's Spanish
  (400/404/409/502). 5 tests.
- ✅ Editar (cb3109e, 46d616d): `EditProductView`, owner only, "Editar" in the detail toolbar (others keep "Editar
  precio"). Endpoints `updateProduct`, `productCategories`, `archiveProduct`, `unarchiveProduct`. Saving re-fetches
  the product (detail, list, cache) the way Editar precio's save ends; Precio and Pausar update the row in place.
  `Product.medicationDefinitionId` (from GET /products/:id) shows "Usar nombre generado". Refusals in an alert.
- ✅ Archive (cb3109e, 3be07d7): "Archivar producto" with a confirm; on success the product leaves the cache
  (`ProductCacheManager.deleteProduct`), the list and the recents, and the detail closes once the sheet is gone.
  `ProductFilter.archived` (owner only, no count badge, `filter=archived`), rows with "Desarchivar" and no detail;
  the unarchived product returns with the next sync. 3 tests (+1 existing test now passes `showsArchived`).
- Departures from the board: no category note (it's about Información del producto, slice 5); one "Código de barras"
  field until slice 3; whole name only, no preview of the generated name (the API has none); "Pausar venta" says
  what the existing Pausar does ("Deja de alertar en {tienda} hasta que recibas inventario", not "Deja de aparecer en
  Square"), and shows only when Pausar is available; the Square row is a plain "Sincronizado · hace …" / "No está en
  Square" (`SquareSyncStatusLine` is the failed-push warning for receivings, it doesn't fit); the archive confirm's
  copy is new (the board has none). No separate view model: the view is thin like Editar precio, rules in FarmaciaKit.
- Open:
  - **Ops (fixed, farmacia-ops `fix/product-rename-display-name` aeba225, in review, ships with all of #21 in one
    push):** PATCH now sets `squareProductName` with `name`. Until that deploys, a renamed product keeps its old name on
    screen (never updates for a product not in Square). Fredy decides whether Editar ships before it, with the name
    field hidden (proposed), shown, or held.
  - Smoke (step 6): owner edits name, categoría, SKU (taken → message), description clear; a medication's generated
    name; archive with stock (409 text) and without; Archivados → Desarchivar; a manager still sees "Editar precio".

- **Review fixes (reviewer agent, 2026-12-03):** (Medium) archiving removed the list row while the Editar sheet was still
  closing, popping the detail from under it: the row is now removed in the sheet's `onDismiss`, with `dismiss()`.
  (Medium) archiving from Alertas left the row there (and a second Archivar got a 409): Alertas' detail now passes
  `onProductArchived` and `AlertListViewModel.remove(id:)` drops the row. (Low) Desarchivar ignores a second tap while
  one is in flight.
- Fixed: Editar is disabled until the detail's first refresh has loaded the full product (the list row lacks
  `medicationDefinitionId` / `squareDescription`, so the form would start with empty fields and no "Usar nombre generado").
- Low, left: after Desarchivar the product reaches the local cache on
  the next Todos sync (the scanner falls back to the server meanwhile); a fast local archive refusal could try to show
  its alert while the confirm dialog is still closing (different views, not the stacked-modifier pattern; check in the
  simulator).

- **Slice 5 note (ops, 2026-12-03):** a PARTS product refuses a bare `name` / `useGeneratedName` with 400 "En modo de
  partes el nombre se construye solo…". The Editar screen must know a product's `nameMode`: for PARTS, edit the base and
  the chosen parts; to give it a direct name, send `nameMode: 'WHOLE'` with `name` in the same PATCH. Until ops
  deploys (one push for all of #21) no product is PARTS, so the screen as built is not affected. `labName` matches an
  existing laboratory ignoring case and keeps its stored casing.

### Slice 3 — Codes (after ops builds) · Slice 4 — Merge (after ops builds)
Planned when the shapes are live; the board's flows as decided in D5–D6.

## Not in this epic
Editing medication fields; undoing a merge.
