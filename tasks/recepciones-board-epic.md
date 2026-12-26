# Recepciones board

Board: `docs/design/boards/Recepciones.dc.html`. Branch: `feature/recepciones-board`.

## Rules (design, 2026-12-25)
- Purchases from suppliers only; transfers between stores don't count.
- Owner: each store and "Las dos". Manager: their store, no switch. Accountant and cashier: no access (the server refuses them).
- Totals: cost, pieces, receivings. Then "Por proveedor" (most to least, "Sin proveedor" always last) or "Por producto" (top 5).
- Opens from Inicio and Reportes only. The single receivings are in Movimientos (Recepciones filter).

## Choices the board doesn't draw
- The board shows a fixed month: the screen has the Día / Semana / Mes / Año strip and "Otras fechas" of Resultados (`ReportDatesBar`), and opens on Inicio's period.
- Opens on the session's store.
- "y N productos más" is plain text on the board; here it opens the whole list, which the old report already showed.
- A product opens only for the session's store, as in Valor del inventario.
- Supplier rows open nothing: the Proveedores board is one product's suppliers, not a list of suppliers, and Movimientos can't show the same dates.
- Nothing received shows "Sin recepciones".

## Steps
- [x] `Purchases` and `ReceivingSummaryReport` in FarmaciaKit, with tests
- [x] Screen and loader; old report, `ReportsViewModel` and `ReportsShared` removed
- [x] Reviewer approval, phone check, merge (PR #30)

## Open
- [ ] A supplier's row could open its receivings once Movimientos takes dates.
- [ ] Not seen on screen: "Sin proveedor" with data, a store that fails to load, the manager's view.
