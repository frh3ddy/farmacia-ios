# Inicio from its board

**Status:** design was asked on 2026-12-24 for the logic, the states, the roles and the flow. Built so far: the figures of "Lo que deja" (`StoreMonthResult`).
Board: `docs/design/boards/Inicio.dc.html`. Screen: `DashboardView`. Part of S32 in `canvas-plan.md`.

## Already decided by Fredy
- Every role gets Inicio, for the store in session. The manager gets the owner's board without Configurar; cashier and
  accountant get a trimmed one (2026-11-25).
- The manager sees sales, profit on goods, merma and the stock's value; never what the store leaves, its expenses,
  what's unpaid or Ganancia del negocio, as the server already does (2026-12-24, replaces "the same board").
- Horas pico and the number of sales stay on Inicio. Units sold, receivings and adjustments leave Inicio (2026-12-24).
- The period is back on Inicio (Fredy, 2026-12-24, the board shows only the month): the Nómina board's strip (Día,
  Semana, Mes, Año) and arrows, opening on this month. The reports open on the same period; the unpaid note is this
  month's only; the stock's value doesn't change with it.

## What the server gives (read 2026-12-24)
- `GET /inventory/reports/dashboard`, by default this month so far. `operatingExpenses` and `netProfit` only for owner
  and accountant; the cashier gets it without costs.
- Net profit = gross − expenses − merma + Yastás, as the board. `ProfitLossLines` already adds the rows up.
- "Faltan por pagar": `pendingExpenses` on `GET /inventory/reports/profit-loss` (owner and accountant).
- Ganancia del negocio: `profit-loss` without a store.
- `valuation`: owner, manager, accountant. `receiving-summary`: owner, manager.
- `GET /store-setup/checklist`: owner only.

## Open
- [x] The cashier keeps only sales; the accountant sees everything but the Recepciones, Merma and Horas pico links, which the server refuses.
- [x] Resultados, Valuacion and Configurar have their boards now.
- [x] The manager's merma: top-level `shrinkage` on the dashboard (ops, live).
- [x] Money expired and expiring within 90 days: added up from `/inventory/aging/expiring?withinDays=90` (`StockValueSummary`).

## Design's answers (2026-12-24)

- Not on the board, ours to define: a loss, no sales yet, loading, failures, how old offline data is.
- "o más" in the unpaid note: only when an expense has no amount yet. Nothing unpaid: no note.
- An expired or expiring lot can also be in "Más de 90 días en estante"; nothing is subtracted from the total.
- "Este mes": Recepciones, Merma, Horas pico. Configurar disappears at 4 of 4.
- Resultados draws a manager's view (goods only). Fredy's decision stands: on Inicio the manager doesn't get expenses or net profit.
- Boards now in the repo: Configurar, HorasPico, Recepciones, Resultados, ResultadosDetalle, Valuacion.

## Steps

- [x] 1. The screen: Resultados, Ganancia del negocio, Valor del inventario, Este mes, ¿Cómo funciona? (`InicioView`).
  The unpaid note groups bills with the same name and names the three largest. Horas pico is a link, as on the board,
  instead of the grid. Reports open on the current month, so their figures match Inicio's, with quick periods in "Periodo".
- [x] 2. Configurar: the owner's card on Inicio until 4 of 4, its screen (`StoreSetup`) and "Quién recibe" (`ReceivingPlan`).
  It says Conteo general (renamed), and leaves out the board's "Hoy: Oriente pediría 255 uds" lines: the server can't
  say what each option would order. "Quién recibe" changes every store in one request.
- [ ] 3. The boards behind the links: Resultados and ResultadosDetalle (PR #28), Valuacion (PR #29) done; Recepciones and HorasPico built, waiting for the phone check.
- [x] Cashier: the period's sales and number of sales, never costs or profit (Fredy, 2026-12-24).
- [x] Ops: `shrinkage` on the dashboard, live on production (ebb5b76).
- After the review of f1fa94d: every section of the profit report adds up to its total (general expenses, returns and
  Yastás have rows, `ProfitLossStatement`), and any figure that fails to refresh sets the note (`RefreshState`).
- [ ] Optional, needs ops: while Square is down, `/expenses/pending` also lists payroll weeks already paid and doesn't send
  `hasPayments`, so the note can name one that's settled.
- [x] "Quién recibe" for every store at once (review of 4939c46): `GET/PUT /inventory/receiving-plan`, one transaction.
- [x] **Release order:** ops' `/inventory/receiving-plan` is on production (checked 2026-12-25).

## Fredy's list, 2026-12-28

- [x] Ajustes › Este teléfono › "Inicio empieza en": Hoy, Esta semana, Este mes or Este año. Per phone, not per person.
- [x] Productos: the title didn't move to the bar in "Ver todo el catálogo". The sort button left no room for it next to a
  long store name; sorting is now a pill next to "Todo el catálogo". Opening a list starts at its top.
- [x] Product detail: the gap above the first card is the same as between cards.
- [x] Merma: a sale without stock ("Cubierto por una venta", AUTO_SALE_COVER) is not merma and never was; the note at the
  bottom of Merma says so now.
- [x] Review follow-up: "Margen" is gone from the catalog's sort menu. The phone's cache keeps no cost, so it ordered
  nothing, and cashiers saw it too. "Margen bajo" (the filter) comes from the server and stays.
- [x] Review follow-up: the filter and sort pills are 44 pt tall.
- [x] The catalog's sort (Existencias, Precio) orders the whole catalog, or a category: the server does it
  (`GET /products?sort=`, ops 0957bed). If it answers without the order, the pill says "Sin ordenar".
- [x] Coming back to a catalog scrolled past 50 products keeps the rows and the place (`ProductListLoad.keepsPlace`);
  pulling down, changing tab, or archiving or merging a product reloads.
- [ ] "Nombre" still only orders the rows loaded: without a sort the server sends the newest products first, and it has
  no sort by name. Needs ops.
- [x] Product detail: from the second time on it had no title and a gap on top. It was pushed while the quick sheet or the
  scanner was still closing; now it waits for `onDismiss` (Productos, Por pedir, Inventario, Configurar sucursal).
- [x] Photo viewer on the system's scroll view (pinch, double tap, pan with momentum); "Cambiar foto" is in the viewer,
  and a product without a photo adds one by tapping the empty photo. No camera badge on the picture.
- [x] No colored left border on product rows (Productos, Por pedir). Producto's group titles sit above their cards.
- [x] Gastos and Movimientos: a store selector that changes only what the screen shows (`StorePeek`). Another store is read
  only: nothing pays, edits, snoozes, retries Square or opens a product. Only stores where the person's role may read it.
- [x] Gastos: "Falta pagar del mes" shows "—" while Por pagar loads or if it failed ("No se pudo cargar"), never a $0.00
  nobody checked. If a refresh fails it goes back to "—", like the Por pagar card above it.
- [ ] The same selector in Inicio, Alertas and Productos, if Fredy asks (they chose Gastos and Actividad first).
