# Proveedores board ("Costos y proveedores")

Board: `docs/design/boards/Proveedores.dc.html`. Branch: `feature/proveedores-board`, on top of `feature/horas-pico-board`.
It is one product's sheet, opened from its detail; not a list of suppliers.

## Rules
- Cheapest first; costs that read the same are equal, and then the preferred supplier goes first.
- Each row: cost, difference with the cheapest, margin at the product's price (amber under 20%, design 2026-12-25), where the cost comes from and when.
- A cost from 6 months on is amber with "hace N meses" (the board's only example; no rule in the design).
- The history opens under its supplier, newest first, ▲ red and ▼ green against the cost before it.
- Sources (ops): INVENTORY_UPDATE is a receiving; MIGRATION and MIGRATION_HISTORY are imported; MANUAL is typed with a new product or a corrected cost.

## Choices the board doesn't draw
- Every row starts closed (the board opens the preferred one).
- A supplier with history that no longer sells the product still shows.
- A supplier's own note stays; automatic ones ("Auto-created from receiving…") don't show.

## Steps
- [x] `SupplierPrices` and `SupplierNote`, with tests
- [x] Sheet
- [x] Reviewer approval, phone check, merge (PR #30)

## Preferido y Agregar proveedor (branch `feature/preferred-supplier`)
Fredy asked for both (2026-12-25). Server: farmacia-ops `feature/preferred-supplier-quote` (a8c006a).
- A mark made by hand stays after receiving from someone else. Without one, the last receiving's supplier is the preferred one, as before.
- "Quitar la marca" leaves that supplier preferred until the next receiving from another.
- Agregar proveedor asks for the supplier and the cost per piece. It receives nothing and doesn't move stock, the current cost
  or the preferred one. For a supplier already listed, it replaces the price and says so before saving.
- The product's cost (detail, margin, Editar precio, warnings) is what was last paid: the supplier of the newest purchase, at its
  corrected cost if it was fixed. A mark or a quote never changes it (`UnitCost`). On the local database it gives the same cost as before for
  3,388 of 3,389 products. Recibir's "Anterior" is different on purpose: the chosen supplier's price on record, a quote included.
- Until the cost history loads, Costo shows as loading; if it fails, the stock's average, never a supplier's price that could be a quote.
- Needs the server to save quotes with source `QUOTE` (asked to ops 2026-12-26); with `MANUAL` they count as paid.
- Owner and manager; the accountant only reads. No confirmation, as on the board: it can be undone.
- With a server that doesn't send `preferredByHand` yet, the mark button doesn't show.
- [x] `SupplierPrices.Action`, `SupplierQuote`, with tests; sheet and form
- [x] Server deployed (ops, main d2881cc, 2026-12-25)
- [ ] Server: quotes saved as `QUOTE`, deployed before this is merged
- [ ] Reviewer approval, phone check, merge
Seen in the simulator: marking a supplier and its note, the form and its missing fields.
Not seen: saving a quote (the simulator's keyboard wouldn't type), "Quitar la marca", dark, large text, accountant.
