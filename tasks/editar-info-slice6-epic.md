# Editar producto — slice 6: medication data + per-category attributes (#21)

Status: **scoped 2026-12-06; 6a, 6b built; 6c built (not committed, simulator smoke pending); 6d (template editor) open.** Signal: design 9d3d4d6 ("Fredy said yes, queue it").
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

## As built (6c, `feature/editar-attributes`, stacked on 6b; not committed; simulator smoke pending)
- FarmaciaKit `ProductAttributes.swift`: `ProductAttribute`, `ProductAttributesRequest`, `ProductAttributesResponse`,
  `AttributeKeysResponse`, and `AttributeEditDraft` — rows (stable `id`), `add(key:)` / `remove(id:)`, `canAdd` (< 20),
  `body` (trimmed, a fully blank row left out), `isDirty` vs the loaded list, `error(for:)` / `error` mirroring the API
  (key 1–40 and value 1–200 counted in UTF-16 like JS, a repeated key ignoring case flagged on the later row, ≤ 20),
  `suggestions(_:)` (API order, minus used keys ignoring case, at most 4 — the board's slice). `ProductEditDraft.canSave(codes:attributes:)`:
  changed attributes alone allow Guardar, invalid changed ones block it. `NetworkError.Refusal.key` / `APIErrorResponse.key`;
  ATTRIBUTE_INVALID / ATTRIBUTE_KEY_DUPLICATE / ATTRIBUTE_LIMIT / PRODUCT_ARCHIVED are refusal codes and
  `ProductEditDraft.message(for:)` reads them by code, naming the key for INVALID / DUPLICATE.
  Tests: `AttributeEditDraftTests` (18), `AttributeSaveTests` (3), `AttributeErrorTests` (4); red first, and the ones the
  stub passed by accident (trim, blank row, 40/200 edges, 20-row cap) proven by mutating the code.
- App: `APIEndpoint.setProductAttributes(id:)` (PUT) and `.productAttributeKeys` (GET, `categoryId` query only when the
  draft has one; re-loaded when the category changes). `Product.attributes` (detail GET only; nil = not loaded, so the
  section shows "No se pudieron cargar los atributos" and never PUTs over an unloaded list). `EditProductView.attributesSection`
  after Información, non-medication only: name / Valor fields, ✕ "Quitar atributo", the row's error under it,
  "Agregar atributo", chips "+ Key". Guardar: PATCH → codes PUT → attributes PUT (each only when changed); a failure keeps
  the typed drafts; after a good PUT the draft resets to the answer.
- Departures from the board: its own Section titled "Otros atributos" right after the Información card, not a separator
  inside the card; no typed per-category fields (chips/colors/qty) — the API stores plain text, so every row is free text;
  no PRONTO.
- Fixed: after the PATCH goes through, `ProductEditDraft.markSaved()` rebaselines the draft, so a retry after a later step fails no longer re-sends it (2 tests).
- Open: merge sheet doesn't list attributes
  (ops note above); the per-category template editor is 6d.

## 6d — per-category attribute template editor (not built)
- API (deployed): GET /products/categories/:id/attribute-template → `{keys}` (owner, manager; 404 for an unknown category —
  show an error, not an empty list); PUT same path `{keys:[String]}` owner only, same cleaning as attribute keys
  (trimmed, 1–40, unique ignoring case, ≤ 20; ATTRIBUTE_INVALID / ATTRIBUTE_KEY_DUPLICATE / ATTRIBUTE_LIMIT).
- Needs: a design/board placement (category management screen, or from Editar's Clasificación?), a FarmaciaKit
  `AttributeTemplateDraft` (reorderable key list; can reuse `AttributeEditDraft`'s key rules), endpoints, and Fredy's call
  on whether templates should pre-fill empty rows on a product of that category or stay suggestions only (today: chips first).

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

- Por partes prefill (Fredy, 2026-12-07): `ProductEditDraft.selectNameMode(_:)` starts an empty base name from the current name when switching Completo → Por partes (4 tests). No token stripping: if the name already holds marca/medida/piezas, the owner trims the base and ticks the chips.

## Parked (Fredy, 2026-12-07 — "Hold")
- Attributes as parts of the Square/ticket name in Por partes: needs ops (name builder takes attribute keys as parts, rebuild on attributes save, Square rename, 32-char hint). Not asked of ops yet.
- Attributes on medications (hidden today; the API allows them; the board marks it PRONTO).
- 6d per-category template editor.

## Slice 7 (proposed, Fredy 2026-12-07): fix what the cutover/creation missed, from Editar
Why: prod copy has 459 products in "Medicamentos" without a MedicationDefinition (453 from the 2026-09 import; costs and opening batches are fine, only
`medicationInfo` was never sent at approve-item), plus non-medicines (Colgate, Sensodyne) sitting in that category. Editar must let the owner: change the
category (live), link a medicine to a definition, add attributes to non-medicines (live).
- **7a — "Agregar información de medicamento"** (owner, only for a product with no definition): picker over existing definitions (search) or a small form
  (name, form, route, strength, ingredients). Needs ops: POST /products/:id/medication, definitions search, form/route lists, ingredient suggestions. Asked 2026-12-07; waiting for the contract.
- **7b — worklist (idea, not asked):** a "Por corregir" list in Productos (unlinked in Medicamentos, empty Marca/Medida) so the owner doesn't have to hunt. Needs a filter/endpoint from ops; decide after 7a.
- Local testing: the app's product cache still holds the OLD local DB's rows; delete and reinstall the app after the prod-copy restore.

## As built (7a, `feature/editar-medication-link`, not committed; ops NOT deployed — coded against the contract + ops's local uncommitted code; simulator smoke pending)
- FarmaciaKit `MedicationLink.swift`: `ActiveIngredient(s)Response`, `MedicationDefinitionSummary` (+ `detail` "Tableta · Oral · 500 mg"),
  `MedicationDefinitionsResponse`, `MedicationOptionsResponse`, `MedicationLabels` (Spanish FORM/ROUTE, same words as ops/web; unknown value →
  "Nebulizer liquid"), `MedicationLinkRequest` (one of definitionId / definition, nil keys left out, cantidad as `Decimal`), and
  `MedicationLinkDraft`: mode Buscar uno / Crear uno nuevo; ingredients by pick (sent as `activeIngredientId`) or typed (sent as `name`; a typed
  name equal to an existing name or alias, any case/accent, is added by id), no duplicates, 1–10; `problem` mirrors DEFINITION_INVALID in the API's
  order (forma, vía, concentración, ≥1 principio activo, a typed cantidad must be > 0, "0,5" accepted); `suggestions` by name or alias, case- and
  accent-insensitive, ≤ 6, minus added. `MedicationLink.message(for:)` by code (DEFINITION_INVALID names the field; DEFINITION_NOT_FOUND,
  ALREADY_A_MEDICATION, NOT_A_MEDICATION, PRODUCT_ARCHIVED); `failure(linking:)` / `failure(unlinking:)` are nil for ALREADY_A_MEDICATION /
  NOT_A_MEDICATION (lost answer or a concurrent link: re-fetch, not an alert). `NetworkError.Refusal.field`; the three new codes are refusal codes.
  Tests `MedicationLinkTests.swift` (27: draft 12, suggestions 4, labels 7, errors 4), red first.
- App: `APIEndpoint` `.linkMedication` (POST) / `.unlinkMedication` (DELETE) `/products/:id/medication`, `.medicationDefinitions`,
  `.medicationOptions`, `.activeIngredients`. New `MedicationLinkSheet` (pbxproj by hand). Editar: a row after the medication section — "Vincular a un
  medicamento" (no definition) or "Quitar información de medicamento" (confirm dialog); disabled with "Guarda o descarta tus cambios antes." while
  anything is typed (both close Editar). Success → `Change.medicationLink(toast:)` → detail re-fetches + toast.
- Open: no "Usar nombre generado" prompt after linking (the toggle is in Editar once it reopens as a medication); no merge of definitions; 7b worklist.

## As built (Nuevo producto "Run 2": Información del producto card, not committed; simulator smoke pending)
- ✅ FarmaciaKit `NewProductInfoDraft` (+ `ProductInfoField`): the board's ATTRS / SUGGEST / COLORS (NewProduct.dc.html, same table as
  Editar.dc.html), matched by category / subcategory name, accents and case aside, with aliases for the store's names (Higiene y cuidado
  personal → personal, Bebés y maternidad → bebe, Material de curación → curacion, Cuidado de la piel → personal/Piel, Salud sexual →
  personal/Salud sexual; anything else → otros). Where each field goes, matching Editar: marca → `labName` on POST /products
  (`CreateProductRequest(brandName:)`); medida / estéril / piezas → PATCH /products/:id (`size`, `isSterile`, `pieces`) after the create; every
  other field → an attribute keyed by its label ("Color", "Tamaño", "Contenido" = "200 ml"…), then the custom rows (AttributeEditDraft),
  PUT /products/:id/attributes after the create. Limits: 20 attributes counting the filled fields, value ≤ 200 (UTF-16), a custom name repeating a
  filled field's label is refused, piezas > 0, counts ≤ 5 digits. Key chips: the API's attribute-keys minus the card's labels, board SUGGEST when
  the API has none. Tests `NewProductInfoDraftTests` (17 + 5 arguments) and `CreateProductRequestTests.brandName`, red first.
- ✅ App: `ProductInfoCard` (pbxproj by hand) in the Run 2 slot; shown for a chosen non-medication category, owner only (PATCH and PUT are
  owner calls; a manager creating a product doesn't see it). Its text fields join the keyboard bar. A card error blocks Guardar (shown on the card).
- Decided: a failed PATCH/PUT after a good create keeps the product and says "No se guardó la información del producto …: agrégala desde Editar"
  (no retry in Nuevo producto: the create is done). Offline: the create queues with the marca; the PATCH/PUT are edits, which the offline queue
  never holds (OfflineReplay), so the alert says that info wasn't saved.
- Open: the board's "Detectado del nombre · verifícalo" (pre-filling fields from the name) is not built; a manager gets no card (could show
  Marca alone); category matching by name is a fixed alias list — a category renamed in the store falls back to "otros".

## As built (Editar redesign, 2026-12-09, `feature/editar-medication-link`, not committed; simulator smoke pending)
Fredy's flow: wand icon on Nombre (preview, no Completo/Por partes), medication card loaded and editable, non-medicine info card loaded, Nuevo-producto look, no link buttons. Design board: farmacia-design b0c4a05. Ops: match/relink/readout on ops local main b6b86f5 (NOT deployed).
- ✅ Decision: editing a linked medicine's info affects ONLY this product (supersedes "Esto cambia N productos" / PATCH definition): match → POST/PUT /products/:id/medication; "Ya existe … Usar el existente".
- ✅ Kit (TDD): MedicationInfoDraft(loading:), MedicationEditPlan, GeneratedName, EditProductSave (steps + honest partial failures + baselines), NewProductInfoDraft(loading:)/moveTemplate, rename WHOLE for PARTS, whole-word name parts; dead link-sheet code removed.
- ✅ Review fixes: "Usar el existente" validates like Guardar; retry re-baselines; isSubmitting guard; 20-attribute move no longer overwrites; Cancelar asks for half-filled card; detail refetches after Editar (no empty card).
- Open: nothing checked on screen yet (wand, relink + "Ya existe", partial-failure retry, price card at AX sizes, 20 attributes); Costo stays read-only (Fredy undecided on editing it; would need an ops write path touching FIFO); Sucursales y Square read-only (PATCH accepts neither); photo button not built; CHANGED_MEANWHILE only guards a race inside one request (no "expected definition" in the PUT body); `MedicationLink.failure(linking:/unlinking:)` now test-only.
- Deploy gate: ops link routes (d069b3c) + readout (fa9145b) + match/relink (b6b86f5) deployed BEFORE any iOS build with this.


## Nuevo producto takes Editar's rhythm (2026-12-11, not committed)
Section headers "Precio y costo", "Clasificación · opcional" and "Información" (when a medication or product card shows) split the cards like Editar's; the Nombre placeholder is `ds.muted` instead of the default faint. Same gutter (12) and row gap (7) as Editar already had. The board (NewProduct.dc.html) still shows the old single "Más detalles" divider: design to sync.

The reusable rules (section headers, ink/muted text, empty-prompt size, bar, presentation) are in `docs/design/form-screen-style.md`: apply them as each other screen is redesigned. The empty Nombre prompt is now `.body` (typing switches to title3).
