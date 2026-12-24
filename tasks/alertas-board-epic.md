# Epic: Alertas from the board

Board: `docs/design/boards/Alertas.dc.html` (+ `PorPedir`, `Sugerencias`). Logic from design: `tasks/ios-handoff.md`, 2026-12-24.

1. [x] Root: `AlertsOverview` (rows, failed sections, "Todo en orden"), one `AlertsViewModel` with three independent loads.
2. [x] Lists: Faltan, Margen bajo and Pausados (`AlertProductsView`, `AlertProductLine`), Vencidos y por vencer (`ExpiryAlerts`), Dinero detenido (`StalledMoney`).
3. [x] Por pedir (owner/manager; replaces Faltan for them): `GET /inventory/purchase-needs` (`PurchaseNeeds`, `PurchaseNeedsView`). Supplier, unit cost and the order total need ops branch `feature/purchase-needs-supplier` (not deployed on 2026-12-24); without it the screen works and leaves them out.
4. [x] Sugerencias para pausar (owner/manager): `GET /inventory/pause-suggestions`, dismiss and pause (`PauseReview`, `PauseSuggestionsView`).

## Differences from the board
- Por vencer looks 90 days ahead, not 60: Productos' Por Vencer chip and `Expiry.warningDays` use 90, so the counts agree.
- The board has no state for a failed section, a row at 0 or a category signal: a failed one keeps its row with "No se pudo cargar", a row at 0 is hidden, and a category shows as SOBRESTOCK, last, outside the total.
- The store shows once, in the switcher. Pushed lists don't repeat it.
- Margen bajo's row doesn't name the limit: `/products/counts` doesn't send it.

- Por pedir: no Todo chip, filter sheet or scan button; three sorts (urgency, days left, best sellers) instead of eight. The explanation doesn't say "2 semanas": the store can change it.
- Por pedir's row on the root counts what's to be ordered (from the needs, so it includes the stores this one buys for) and doesn't show the order's cost.
- Sugerencias: the title is short (the full one was cut). Pausing several asks for the reason in a system menu, with no note (the API takes none). No Deshacer: discarding asks first, and a pause is undone with Reanudar. No saved list offline.

## Review fixes
- Vencidos and Dinero detenido reload on the way back from a product (a lot written off was still listed).
- A row that leaves its list (Reanudar, received) goes when the list is back, so its detail doesn't close (`DeferredRemovals`).
- A product with both stalled signals shows the larger amount. An empty Faltan section says so.

- Sugerencias: pausing everything on the last page goes back a page (past the end the server answers no rows and a total of 0), and a slow page can't replace a newer one.

## Checked
- Simulator, owner, Farmacia Lolita: root, the lists except Dinero detenido's own (it had one signal), a product opened from Vencidos.
- Pausados → product → Reanudar: the detail stays open and the row is gone on the way back.
- Por pedir at a store that buys for another (local setting, restored): the root and the list agree, and the total splits.
- Por pedir: 18 products, the supplier filter with its total, the quick sheet. Sugerencias: paused 2 and discarded 1 (local database, restored).
- Not seen on screen: an equivalent's Pausar… (none in the local data), a store that buys through another (`Lolita envía`), a product with no cost, saving Ajustar or Recibir from Por pedir's sheet, a cashier or accountant, a failed section, "Todo en orden", an expired lot.

## On Fredy's device, when it happens for real
- [ ] The next time there is a real expired lot: write it off from Vencidos y por vencer, go back, and the lot is gone. Not with a made-up lot: a write-off reaches Square.

## Known, very narrow
- Margen bajo: a product archived while its detail is refreshing can stay listed until the next pull (`update` undoes `remove`).
