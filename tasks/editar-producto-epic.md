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

## Slices 3–5 (all #21 API live in prod since ops 58cc20f; plan written 2026-12-03)

One branch and one review per slice, stacked: `feature/editar-barcodes` (step 0 + slice 3) → `feature/editar-merge`
(slice 4) → `feature/editar-info` (slice 5). Each is tested first, reviewed by the `reviewer` agent, then sent to the
reviewer session, and merged only with Fredy's OK. Board: `docs/design/boards/Editar.dc.html` and `Productos.dc.html` at
farmacia-design 24fe5af (synced on `docs/design-sync-editar-s38` until it merges; or read farmacia-design directly).
Shapes: farmacia-ops `tasks/inventory-handoff.md`, entries 2026-12-02 "barcodes + new category" and "merge + preview",
2026-12-03 "product info + name from parts" and its fix note.

### Step 0 — Archive matches the board (slice 2 follow-up)
- The confirm text and the refusal follow the board: the 409 "Tiene existencias; ajústalas antes de archivar" shows the
  stock per store (from `GET /products/:id/stock`) and a "Contar existencias" action that opens the app's count flow for
  this product (if the count flow can take a product; else it closes Editar and says where to count). A product with
  no stock archives in one step and the toast reads "«{nombre}» archivado · Puedes desarchivarlo en Productos ›
  Archivados".
- Test first: the refusal text for the stock per store and the toast text (FarmaciaKit).

### Slice 3 — Códigos de barras and "+ Nueva categoría"
API: `GET/PUT /products/:id/barcodes` (owner, manager reads), `POST /products/categories`, `barcodes: [{code, kind}]` on
every product row, `PATCH gtin` still sets the main code.
- **Models (FarmaciaKit):** `ProductBarcodes { main: Code?, extra: [Code], retired: [Code] }`, `Code { code, since,
  retiredAt }` (dates are ISO strings); `ProductBarcodesRequest` (the PUT replaces the whole set).
- **`BarcodeEditDraft` (FarmaciaKit, test first):** starts from GET; actions `makeMain(code)` (old main becomes
  extra), `retire(code)` (not the main), `remove(code)` (not the main; the only code can't be removed: "Es el único
  código. Agrega otro para cambiarlo."), `add(code, asNewPresentation:)` (the new code becomes main and the old main is
  retired when on, the board's default; else it's extra); validation 8/12/13/14 digits, `0`+13 → 13 (reuse
  `ProductEditDraft`'s rule), a code already in this product is refused ("Ese código ya está en este producto"); `body`
  = `{ main, extra, retired }`; `isDirty`; the sections and tags (PRINCIPAL / ADICIONAL / YA NO LLEGA) and the meta
  line ("Desde 4 sep 2026"; retired: "Sigue escaneando lo que queda en anaquel · desde …") through `StoreClock`/
  `LocalDay`, never a hand-rolled formatter.
- **Taken code (FarmaciaKit, test first):** `TakenCode.make(scanRows:, stockRows:, thisProductId:)` drops this product's
  own row and describes the other: name, "12 uds en Oriente", "creado el 19 nov". Three cases as the board draws them:
  free ("No está en el catálogo · se agregará a este producto"), taken by a live product (offers "Revisar fusión", slice
  4), taken by an archived product or one at another store (the scan doesn't find those, so the board has its own wording
  and the app can only say it's free; check what the PUT answers). Lookup: `GET /products?search=<code>&exact=true` then
  `GET /products/:id/stock`.
- **Offline scan:** `Product.barcodes` is decoded and cached (`CachedProduct` gets an optional `extraCodesJSON`: a
  lightweight SwiftData migration, nil for old rows), and `BarcodeLookup.matches` and `ProductCacheManager.findByGtin`
  also match extra and retired codes. Test first on `BarcodeLookup.matches`.
- **Category:** "+ Nueva categoría" and "+ Nueva subcategoría" in the pickers: a small name sheet, `POST
  /products/categories { name, parentId? }`, then the new one is selected and `CategoryTree` includes it; 409 "Ya
  existe esa categoría", 400/404 shown as the API's Spanish. Test first on `CategoryTree.adding(_:)`.
- **App:** a "Códigos de barras" section in `EditProductView` (the one gtin field is replaced), the add-code flow
  with Escanear (reuse the scanner), the expanding row actions, a save that PUTs only when the codes changed (a main
  change can 502 from Square: "No se pudo guardar en Square; no se cambió nada"), then refetches the product.
- **Smoke (local API restarted by Fredy; products with no Square mapping work, Square returns 401 locally):** add an
  extra code and scan it; make main; retire; remove; "nueva presentación" on and off; a code that is already another
  product's; a new category and subcategory; offline scan of an extra code.

### As built (step 0 + slice 3, `feature/editar-barcodes`, not smoked yet)

- ✅ Step 0 (f328c48): `ArchiveText` (FarmaciaKit): the 409 is told apart by status plus `GET /products/:id/stock`
  (the archive 409s carry no code): stores with stock as "26 uds" rows, the hint "Déjalas en 0 en cada sucursal y
  vuelve a archivar. Para {otras}, cambia a esa/cada sucursal.", the confirm text and the toast. 7 tests.
  `ArchiveProductSheet` replaces the confirmation dialog (one sheet, confirm → refusal in place, through Editar's one
  `.sheet(item:)`); "Contar existencias" closes Editar and the detail opens its Corrección de Conteo once the sheet is
  gone; Productos shows the toast (`ToastBanner`) after the archive. A 409 with no stock ("Ya está archivado") and any
  other failure show the API's Spanish in the sheet.
- ✅ Slice 3 (ce4bf99):
  - `ProductBarcodes` / `ProductBarcodesResponse` / `ProductBarcodesRequest` (the PUT always sends `main`, `null` when
    there is none: the API 400s without the key), `ProductBarcode { code, kind }` on rows (`kind` as text so an
    unknown kind can't fail a list), `rowCodes` for the cache after a PUT.
  - `BarcodeEditDraft`: rows main → extra → retired; `makeMain` (old main → extra, a retired code un-retires),
    `retire` (extra only, dated now), `remove` (not the main, never the only code), `add(_:asNewPresentation:)`
    (on, or no main yet: it becomes main and the old main is retired; else extra), `newCode` (incomplete while
    typing 1–7 or 9–11 digits; refused: not 8/12/13/14 digits, or "Ese código ya está en este producto"; 0 + 13 → 13),
    `actions(for:)` as the board, `tag`, `meta` ("Desde 4 sep 2026" in the store's day via `StoreClock` +
    `DisplayDate.day`), `body`, `isDirty`. A code that changes kind goes last in its group.
  - `TakenCode`: `owner(of:exactMatch:thisProductId:)` (only an exact match, never this product) and
    `make(owner:stock:now:)` → free, or "Este código ya es de otro producto" + "«name» · 12 uds en Oriente · creado el
    19 nov". The app runs the scan's `searchVariants` (exact, every code form), then the owner's stock.
  - `CategoryTree.adding(_:)`, `CreateCategoryRequest` (trimmed name, no `parentId` key at the top level),
    `CreateCategoryResponse`.
  - Offline scan: `BarcodeLookup.matches(sku:gtin:barcodes:variants:)` matches extra and retired codes;
    `Product.barcodes` decoded; `CachedProduct.extraCodesJSON: Data?` (a new optional attribute on the unversioned
    schema = SwiftData's automatic lightweight migration, nil on old rows and for products with no extra codes);
    `findByGtin` also reads the rows that have extra codes and matches them in memory (few rows; ponytail note);
    `ProductCacheScope.key` gains `|codes`, so each phone's cache is cleared and downloaded once with the codes.
    A detail refresh (GET /products/:id has no `barcodes`) keeps the cached codes; a PUT writes them
    (`setExtraCodes`).
  - `ProductEditDraft.canSave(codes:)` (fields or codes changed, fields valid); an unchanged stored code no longer
    blocks other edits (the code field is gone from the form). 28 tests for slice 3.
  - App: `EditBarcodesSection` replaces the "Código de barras" field: rows that open their actions, the add form
    (Escanear through Editar's one sheet: `ProductBarcodeScanner`), the check, "Es la nueva presentación" (on by
    default, shown when there is a main code). Guardar PATCHes what changed, then PUTs the codes when they changed;
    a failure after a successful step still refreshes the detail. "+ Nueva categoría" / "+ Nueva subcategoría" are
    picker rows that open a name sheet (also through the one sheet); the new one is selected. The subcategory
    picker now shows whenever a category is picked (so "+ Nueva subcategoría" is reachable).
- Departures from the board: no toast with Deshacer for code edits (they wait for Guardar; Cancelar drops them);
  the taken-code box has Cancelar only and no fusion hint until slice 4 adds "Revisar fusión"; a retired code's
  "desde" is its `retiredAt` (when it stopped arriving), the board shows `since`; the category note stays out (slice 5).
- API gaps (checked in farmacia-ops `product-barcodes.ts`, `products.service.ts`):
  - `PUT /products/:id/barcodes` does not refuse a code that is on another product (`ProductBarcode` is unique only
    per product), so a code of an archived product or another store's one-store product (which the scan can't see)
    is saved on both. The app can only say "No está en el catálogo" for those two board states.
  - `GET /products/:id` has no `barcodes` (only list, search, scan and sync rows do).
  - The archive 409s have no `code`; the app uses status + stock (no message text).

- **Review fixes (reviewer agent, 2026-12-03):** (Medium) the taken-code check stopped at the first exact hit, so a code
  stored here as 13 digits and by another product as 14 looked free: `BarcodeLookup.exactResponses` asks every form and
  `TakenCode.owner` sees all of them (2 tests). (Medium) after saving codes the cache kept the old main code in `gtin`:
  `setExtraCodes(_:main:productId:)` now writes it too. (Low) the misplaced doc comment on `deleteProduct`. Left as
  Lows: a failed PUT after a good PATCH resends the (idempotent) PATCH on retry; only the first other owner is
  described when several own a code; `ProductEditDraft` still takes `gtin`.

### Slice 4 — Fusionar productos
API: `GET /products/:id/merge-preview?into=<keptId>`, `POST /products/:id/merge { intoProductId }` (owner). `squareLinks`
replaces `archivedSquareItems`. No undo (Fredy 2026-12-01).
- **Models (FarmaciaKit):** `MergePreview` (barcodes with `becomes`, `lots{count,units,byStore[…keptBefore,keptAfter]}`,
  `movements{…}`, `supplierCosts[…]`, `squareLinks`); `MergeResult`.
- **`MergeSummary` (FarmaciaKit, test first):** the sheet's lines from the preview: "Código … · principal", "Existencia
  12 uds en 1 lote · Oriente", "Movimientos 3 · ventas y recepción" (only the non-zero kinds), "Costos de proveedor
  Mx $11.45", "{Tienda} pasa de 26 a 38 uds", the "Se archiva X / Se queda Y" header, the footer "No se puede
  deshacer." and "El producto archivado sale de Square; sus ventas pasadas se quedan en el historial de este." (shown
  when `squareLinks` > 0). Money in Decimal.
- **Refusals (test first, by status, Spanish text shown as the API sends it):** units differ, open transfer or count,
  archived, "se vende solo en…", self-merge, Yastás; 502 Square.
- **Entry points:** from the taken-code card ("Revisar fusión", as drawn) **and** a "Fusionar productos" row in Editar
  with a product picker (reuse `ProductSearchPicker`, excluding this product). Which product stays: this one (the
  board's "Se queda Gasa 10x10 c/10"; `:id` is merged away, so the call is made on the other product with
  `intoProductId` = this one).
- **App:** a sheet with the preview, a destructive "Fusionar" button, loading and error states; on success: the toast
  "Productos fusionados · {n} uds pasaron a este" with no Deshacer, the merged product leaves the list and cache
  (`removeProduct`, and sync `removedIds`), this product refetches.
- **Smoke:** merge two local test products with stock in two stores (no Square mapping); a refused merge (different
  units); the preview numbers match the result.

### As built (slice 4, `feature/editar-merge`, not smoked yet)
- **FarmaciaKit (test first, `MergeSummaryTests`, 11 tests):** `MergePreview` (decodes the real shape; cost as an exact
  `Decimal`), `MergeResult` (`kept` isn't decoded: the app refetches), `MergeRequest`, and `MergeSummary`: the header,
  the lines (codes as "adicional"/"ya no llega", Existencia per store, Movimientos only the non-zero kinds, Costos de
  proveedor, "Se mantiene"), the foot (per-store "pasa de X a Y uds", Square line only when `squareLinks` > 0),
  `toast(units:)` and `failure(for:)` by status (the API's Spanish as sent; Square 502 and no connection offer Reintentar).
- **App:** `MergeProductsSheet` (a picker, or a preset duplicate, then the preview and a destructive "Fusionar"; the
  same sheet, so no stacked presentations); `.merge(MergeTarget?)` in Editar's single sheet host; a "Fusionar productos"
  row in Editar; "Revisar fusión" on the taken-code card (`EditBarcodesSection`). This product stays, so the call is
  `POST /products/{other}/merge { intoProductId: this }`. After it, Editar closes, the detail drops the merged product
  from the cache and the list (`onProductMerged`: Productos and Alertas), refetches itself, and shows the toast in a
  `ToastBanner` on the detail.
- Units in the toast come from the preview's `lots.units` (the result only counts lots).
- Departure: no Deshacer (Fredy), and "Pasa a este producto" says "adicional" for the merged main code (the API turns it
  into an extra code), where the board's older copy said "principal".

### Slice 5 — Información del producto y nombre por partes
API: `PATCH /products/:id` with `labId`/`labName`, `size`, `isSterile`, `pieces`, `nameMode` WHOLE|PARTS, `baseName`,
`nameParts` (subset of brand, size, sterile, pieces). `GET /products/:id` returns `laboratory`.
- **`ProductEditDraft` grows (test first):** Información (non-medication products only; medications keep the whole name
  and "Usar nombre generado", no chips): marca (a laboratory picked or typed: `labId` for a known one, `labName` for a
  new one, `''` clears), medida (text, `''` clears), estéril (bool), piezas (positive integer, "Las piezas deben ser un
  número entero mayor que cero"). Name: a Completo/Por partes switch (`nameMode`); in PARTS mode the body carries
  `baseName` and `nameParts` and **never** `name` or `useGeneratedName`; to give a PARTS product a whole name, the body
  sends `nameMode: 'WHOLE'` together with `name`; switching back remembers the base and parts. The built name preview
  ("Así se ve en la app" and "En Square y el ticket") is computed in FarmaciaKit with the server's order: base → marca →
  medida → "Estéril" (only when isSterile) → `c/<pieces>`; a chosen part with no value is left out; it's a preview, the
  server's name wins after save.
- **Laboratories:** how the app lists them: check `GET /laboratories` or the products' labs in the API; if no list route
  exists, typing a name (`labName`) is enough (the server matches an existing one ignoring case).
- **App:** the "Información del producto" section and the "Nombre base" + chips in `EditProductView`; hidden for
  medications; the category note from the board ("Cambian los campos de Información del producto…") when the category
  changes; shows `laboratory.name`.
- **Smoke:** a non-medication product: set marca, medida, estéril, piezas; switch to Por partes and pick parts; the
  preview and the saved name match; switch back to Completo with a direct name; a medication shows none of it.

### Order and smokes
Build 3, review, then 4 on top, then 5. Simulator checks need the local API restarted by Fredy (ops 58cc20f has the
routes; the running process predates it). The Square sandbox token is expired: a barcode-main change, archive or merge
on a product with a Square mapping returns 502 locally, so smoke with unmapped products.

- **Review fixes (reviewer agent, 2026-12-03):** (High) the merge sheet could be closed mid-merge, stranding the result:
  Cancelar is disabled and the sheet can't be swiped away while merging. (Medium) a timeout or lost connection on the POST
  asks the preview again (`MergeSummary.afterLostAnswer`): 404/409 means it went through (toast, refresh), a readable
  preview means retry is safe, otherwise "No sabemos si se fusionó…" with no blind retry. (Medium) after a merge the
  detail also refreshes stock, lots, activity and costs (`refreshDependentData`). (Medium) "Elegir otro producto" when
  the duplicate was picked in the sheet and its preview is refused. Low, left: unsaved Editar edits are dropped when
  Editar closes after a merge; per-kind movement counts; other caches keep the merged row until the next sync.
### As built (slice 5, `feature/editar-info`, not smoked yet)
- **FarmaciaKit (test first, `ProductInfoDraftTests`, 16 tests):** `NameMode`, `NamePart`, `ProductInfo`,
  `ProductNameParts.build` (base → marca → medida → "Estéril" → "c/N", a chosen part with no value left out), and
  `ProductEditDraft` grows `info`, `piecesText`, `supportsInfo`: the body sends `labName` (or `labId: ''` to clear),
  `size`, `isSterile`, `pieces` only when changed; switching to Por partes sends `nameMode` + `baseName` + `nameParts`
  (never `name` or `useGeneratedName`); staying in Por partes sends only a changed base or parts; going back to
  Completo sends `nameMode: WHOLE` **with** `name`. Por partes needs a base name. A medication has no info and no parts.
  Piezas must be a positive whole number (and can't be emptied once set: the API can't clear them).
- **App:** `Product` decodes `size`, `isSterile`, `pieces`, `nameMode`, `baseName`, `nameParts`, `laboratory` (GET
  /products/:id sends the row; Editar is disabled until that load finished); `EditProductView` gets the Completo / Por
  partes switch, "Nombre base", an "Información del producto" section (marca, medida, estéril, piezas), the "En Square y
  el ticket" chips and the "Así se ve" preview.
- Departures: the board's "Información del producto" is a link to another screen; it's an inline section here. The board
  has a "Marca" picker; the app takes the typed name (the server matches an existing laboratory ignoring case). No category
  note.

- **BARCODE_TAKEN (ops 04bbda7, not deployed yet):** `PUT /products/:id/barcodes` answers 409 `BARCODE_TAKEN {productId,
  productName}` for a code another product owns (any kind, archived included; only codes added in that PUT). The app
  words it by code, "Ese código ya es de «…»." (`ProductEditDraft.message`), and never sends `allowDuplicate`. Closes
  the race with the pre-check and the archived / other-store blind spot.

## Not in this epic
Editing medication fields; undoing a merge; per-store merge or code rules.
