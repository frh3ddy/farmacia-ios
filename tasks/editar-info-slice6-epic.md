# Editar producto — slice 6: medication data + per-category attributes (#21)

Status: **scoped 2026-12-06, not approved, nothing built.** Signal: design 9d3d4d6 ("Fredy said yes, queue it").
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
- **6a — curación card redesign** (iOS only, no ops dependency). Steps: FarmaciaKit `InfoGap.count` (missing of Marca/Medida/
  Estéril/Piezas) red→green; `EditProductView` card; simulator check. Smallest, unblocked; do first.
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
