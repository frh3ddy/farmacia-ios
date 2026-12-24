# Epic: Alertas from the board

Board: `docs/design/boards/Alertas.dc.html` (+ `PorPedir`, `Sugerencias`). Logic from design: `tasks/ios-handoff.md`, 2026-12-24.

1. [x] Root: `AlertsOverview` (rows, failed sections, "Todo en orden"), one `AlertsViewModel` with three independent loads.
2. [x] Lists: Faltan, Margen bajo and Pausados (`AlertProductsView`, `AlertProductLine`), Vencidos y por vencer (`ExpiryAlerts`), Dinero detenido (`StalledMoney`).
3. [ ] Por pedir (owner/manager; replaces Faltan for them): `GET /inventory/purchase-needs`.
4. [ ] Sugerencias para pausar (owner/manager): `GET /inventory/pause-suggestions`, dismiss and pause.

## Differences from the board
- Por vencer looks 90 days ahead, not 60: Productos' Por Vencer chip and `Expiry.warningDays` use 90, so the counts agree.
- The board has no state for a failed section, a row at 0 or a category signal: a failed one keeps its row with "No se pudo cargar", a row at 0 is hidden, and a category shows as SOBRESTOCK, last, outside the total.
- The store shows once, in the switcher. Pushed lists don't repeat it.
- Margen bajo's row doesn't name the limit: `/products/counts` doesn't send it.

## Checked
- Simulator, owner, Farmacia Lolita: root, the lists except Dinero detenido's own (it had one signal), a product opened from Vencidos.
- Not seen on screen: a cashier or accountant, a failed section, "Todo en orden", an expired lot.
