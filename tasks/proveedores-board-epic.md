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

## Open, for Fredy
- [ ] "Marcar como preferido": no server route. Every receiving makes its supplier the preferred one, so a mark lasts only until the next receiving from someone else.
- [ ] "Agregar proveedor" (a quote): no server route, and the board doesn't say what it asks for.
