# Editar producto — slice 6: medication data + per-category attributes (#21)

Status: **scoped 2026-12-06; 6a built (see below), 6b/6c blocked.** Signal: design 9d3d4d6 ("Fredy said yes, queue it").
Follows `editar-producto-epic.md` slice 5 (Información del producto: Marca, Medida, Estéril, Piezas, non-medication only, D2).

## What the board asks for (`docs/design/boards/Editar.dc.html`)
1. **Curación card redesign** (live fields only, no new API): Información as a collapsible card, Estéril as Sí/No chips,
   Piezas quick-pick qty row, "FALTA 1 / FALTAN n" gap badge. Board leads. Pure UI + a FarmaciaKit gap-count rule.
2. **Other categories' attributes, custom attributes ("Agregar atributo", suggestion chips)** — PRONTO on the board.
3. **"Información del medicamento"** (principio activo, forma, vía, concentración, presentación) — PRONTO on the board.

## What the API has today (farmacia-ops `prisma/schema.prisma`)
- Product: `labId`, `size`, `isSterile`, `pieces`, `presentation`, `medicationType`, `medicationDefinitionId`,
  `requiresPrescription`, `isControlled`. Written by `PATCH /products/:id` only for the slice-5 four (non-medication).
- `MedicationDefinition` (form, route, strength, ingredients with concentration) exists but is **read-only to Editar**:
  no endpoint edits it, and one definition is shared by many products (brand/generic equivalence), so editing it from one
  product's screen changes every product linked to it.
- **No store for per-category or custom attributes.** Nothing to PATCH.

## Proposed order
- **6a — curación card redesign** (iOS only, no ops dependency). Steps: FarmaciaKit `ProductEditDraft.infoGapCount` (empty Marca/Medida/Piezas) red→green; `EditProductView` card; simulator check. Smallest, unblocked; do first.
- **6b — medication fields.** Blocked on ops. Needs Fredy's decision first (see questions), then an API contract.
- **6c — per-category + custom attributes.** Blocked on ops: needs a data model (JSON attributes per product, or typed
  per-category columns) and a category→template source. Largest; do last, possibly never if 6a covers daily use.

## Questions for Fredy / ops before 6b–6c
1. Medication edit: change this product's link to a different `MedicationDefinition` (pick), edit the shared definition
   (affects all linked products — owner-only?), or only the product-level `presentation` / `requiresPrescription` /
   `isControlled`? Recommend the last two first: no shared-data risk.
2. Are per-category attributes wanted at all for the real catalog (~curación, medicines, grocery)? Which categories?
3. Who may edit medication data (owner only vs manager)?
4. Ops: endpoint + error codes for 6b/6c; same `code`-based errors as slices 3–5.

## Rules carried over
TDD in FarmaciaKit first; no `message` branching; new `.swift` files under `FarmaciaApp/` go in `project.pbxproj` by hand;
reviewer agent before the reviewer session; branch `feature/editar-info-card` for 6a.

## Not in this slice
Merging definitions, clearing Piezas (API can't), archived-product editing.

## As built (6a, `feature/editar-info-card`, smoked on iPhone 17 sim 2026-12-07: badge FALTAN 3→2, chips, quick pick; REVISAR + collapse not exercised)
- `ProductEditDraft.infoGapCount` / `infoGapLabel` ("FALTA 1" / "FALTAN n"; nil at 0), 4 tests. Counts Marca, Medida and
  Piezas; Estéril is a Bool in the app (Sí/No), so it can never be "missing" — the board's count may include it.
- `EditProductView`: Información is a `DisclosureGroup` (open by default) with the gap badge in its header, Estéril as
  Sí/No chips, and a 1–4 quick-pick row under Piezas (the typed field stays). Marca stays typed text.

## As built (6b, `feature/editar-medication-fields`, not committed; simulator smoke pending)
- FarmaciaKit: `ProductEditDraft.MedicationFields` (presentation, requiresPrescription, isControlled) and `medication` /
  `isMedication`; `supportsInfo` unchanged (false for a medication). `Body` sends only changed fields, the presentación
  trimmed, `''` when cleared, never null. `NOT_A_MEDICATION` is a refusal code; `ProductEditDraft.message(for:)` reads
  "Este producto no es un medicamento: no tiene receta, controlado ni presentación." by the code. Tests:
  `ProductMedicationDraftTests` (9), `ProductEditErrorTests.notAMedication`.
- App: `Product` decodes `presentation`, `manualPresentation`, `requiresPrescription`, `isControlled` (raw row on GET
  /products/:id); `editMedication` starts the field from `manualPresentation` (empty = derived, shown as the placeholder).
  `EditProductView.medicationSection`: Presentación field + Requiere receta / Controlado toggles, no PRONTO, footer
  "Vacía, la presentación se arma sola con la forma y el contenido." The board has no copy for receta/controlado.

## Decided (Fredy, 2026-12-07)
- **6b:** product-level fields only on a medication — `presentation`, `requiresPrescription`, `isControlled`. The shared
  `MedicationDefinition` is not edited or re-linked from Editar. **Owner only.**
- **6c:** yes, fully custom attributes on any product (the board's "Agregar atributo" + suggestion chips). Ops owns the
  storage design; iOS waits for the contract. Per-category templates are part of the same ask.
- Ops contract needed: PATCH fields for the three medication fields, and an attributes read/write (shape ops's call,
  `code`-based errors as slices 3–5).

## Contract as built by ops (2026-12-07, local + in review, NOT deployed — wait for the sha)
- 6b `feature/product-medication-fields`: PATCH /products/:id `presentation` ('' clears), `requiresPrescription`, `isControlled`; 400 `NOT_A_MEDICATION`.
- 6c `feature/product-attributes` (migration approved by Fredy): detail GET /products/:id has `attributes: [{key,value}]`;
  PUT /products/:id/attributes `{attributes}` → `{data:{attributes}}`; GET /products/attribute-keys?categoryId= → `{keys:[{key,count}]}`;
  GET/PUT /products/categories/:id/attribute-template `{keys}` (PUT owner only). Codes: ATTRIBUTE_INVALID / ATTRIBUTE_KEY_DUPLICATE
  (both carry `key`), ATTRIBUTE_LIMIT, PRODUCT_ARCHIVED. Limits: ≤20, key 1–40, value 1–200. Remember the SPA allow-list
  (`/products` is already an api prefix).
- Merge (ops, 2026-12-07): the merged product's attributes move to the kept one (kept value wins a repeated key, case-insensitive;
  rest appended up to 20; merged ends with none). merge-preview doesn't return them; the sheet doesn't list them yet (ask ops for a count if wanted).
- GET /products/categories/:id/attribute-template is 404 for an unknown category (same as PUT) — handle it, not `{keys: []}`.
- Same 404 for GET /products/attribute-keys?categoryId=<unknown>: never send a stale/deleted categoryId; omit the param for a product with no category.
