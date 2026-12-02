# S38 Editar producto (#21) — epic

Status: **draft, waiting for Fredy's decisions (D1–D9)**. Nothing built.

Board: farmacia-design `boards/Editar.dc.html` (canvas v292, 2310e3c). It is not synced into `docs/design/` yet
(design session: add it to `sync-ios.json` after Fredy's OK). API: farmacia-ops `tasks/inventory-handoff.md`, #21
entries 2026-11-28 → 2026-12-02.

## What the API has today (farmacia-ops)

| Piece | Route | State |
|---|---|---|
| Edit | `PATCH /products/:id` `{ name?, description?, categoryId?, sku?, gtin?, useGeneratedName? }` | **live** (c099483) |
| Categories | `GET /products/categories` (flat, `parentId` → category/subcategory) | live |
| Archive | `POST /products/:id/archive` · `/unarchive` · `GET /products?filter=archived` | built, in review, **not deployed** |
| Barcodes | `GET/PUT /products/:id/barcodes` `{ main, extra[], retired[] }` | shape agreed, **not built** |
| Merge | `POST /products/:id/merge` `{ intoProductId }` | shape agreed, **not built** |

All owner only, Spanish errors, Square first (a Square failure changes nothing: 502). PATCH: `''` clears description,
category, SKU and barcode; `null` is a 400; 409 `SKU_TAKEN` `{ productId, productName }`; `useGeneratedName` (medications
only) can't go with `name`. An edit stamps the product, so `/products/sync` picks it up (no app work). Archived products
arrive in `/products/sync` `removedIds`.

## Where the board differs from the API (needs a decision)

- **Name:** the board edits a "Nombre base" plus chips (Marca, Medida, Estéril, Piezas) that build the Square name.
  The API takes the **whole name only**, plus "Usar nombre generado" for medications (Fredy, 2026-11-30).
- **Información del producto** (marca, medida, estéril, piezas; medication fields when the category is Medicamentos):
  PATCH can't edit these.
- **Codes** carry a "desde 4 sep 2026" date; the barcode API has no dates.
- **Merge** ends with a toast and **Deshacer**; Fredy decided merge has **no undo** (2026-12-01).
- **"+ Nueva categoría / subcategoría":** no API to create a category.
- The board starts a merge from "Este código ya es de otro producto" while adding a code; the API merges any two
  products with the same units.

## Decisions for Fredy (proposed)

- **D1 Name:** one "Nombre" field (the whole name, as Square and the ticket show it). For a medication, a "Usar nombre
  generado" button that shows the name it would get. No name-part chips.
- **D2 Información del producto:** shown read-only (as today in the detail), not edited here. Editing parts is out of
  scope (Fredy, 2026-11-30).
- **D3 Categoría:** category and subcategory pickers from `GET /products/categories`; no "+ Nueva". Sends the
  subcategory's id (or the category's when it has none). "Sin categoría" sends `''`.
- **D4 Precio y costo, Pausar venta:** rows that open the existing Editar precio and Pausar screens; costo read-only.
- **D5 Codes (slice 3):** principal / adicional / ya no llega, no dates. "Agregar código" with scan or typing; "Es la
  nueva presentación" (on by default) makes it principal and the old principal "ya no llega", as drawn.
- **D6 Merge (slice 4):** no Deshacer. A confirm sheet as drawn ("Se archiva … / Se queda … / Pasa a este producto"),
  with "No se puede deshacer." in red, and **Fusionar** as a destructive button. Started from "Este código ya es de otro
  producto" (as drawn) **and** from a "Fusionar con otro producto" row that opens the product search.
- **D7 Archive (slice 2):** "Archivar producto" in red at the bottom, with a confirm. With stock, the API refuses ("Tiene
  existencias; ajústalas antes de archivar"); the app shows that and a link to Conteo. Archived products: a new
  "Archivados" chip in Productos (owner only) with "Desarchivar".
- **D8 Who:** owner only. "Editar" in the product detail toolbar replaces "Editar precio" (precio moves inside); other
  roles keep "Editar precio" as today.
- **D9 Order:** ship slice 1 (Editar: name, categoría, SKU, código principal, descripción) now on the live PATCH. Slice 2
  (archive) after ops deploys it. Slices 3–4 (codes, merge) after ops builds them. Each slice is its own branch, review,
  and merge.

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

### Slice 2 — Archive (after ops deploys)
Archive/unarchive calls, the stock refusal, the "Archivados" chip, removal from the local cache via `removedIds`.

### Slice 3 — Codes (after ops builds) · Slice 4 — Merge (after ops builds)
Planned when the shapes are live; the board's flows as decided in D5–D6.

## Not in this epic
Editing name parts or medication fields; creating categories; undoing a merge.
