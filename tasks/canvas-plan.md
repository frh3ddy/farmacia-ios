# Plan: build the canvas screens in the iOS app

**Design source:** `~/dev/farmacia-design` (40 boards; since 2026-11-30 it replaces the canvas
`https://claude.ai/artifact/S2rSxJYvnxjPxhqnFWkHFJ`, frozen at Version 292). The boards are
the spec for copy (Spanish, word for word), layout, roles and numbers. Their code comments name the API each one reads.
**Backend:** `farmacia-ops` main at `8f78719` (merged 2026-11-25; deploy started). Gaps are listed in "Ops coverage" below.
**Channel:** `tasks/ios-handoff.md` (untracked, like ops' `tasks/inventory-handoff.md`).
**Status:** draft for Fredy's review (2026-11-25). Nothing built.

## How each screen is built

One screen at a time, with the work it needs (logic, API calls, shared components). Each one runs through the same loop:

0. **Board copy:** the boards live in `~/dev/farmacia-design` (the canvas is frozen at Version 292). Add the screen's
   boards to its `scripts/sync-ios.json` and run `npm run sync-ios` there: it copies the source and PNGs per role
   (`docs/design/boards/<Board>/<Board>-<rol>-<theme>.png`, Piedra and Noche, 402×874 at 2×) here. See
   `docs/design/README.md`. (Changed 2026-11-30; before that, S0 and S21 went with source only.)
1. **Task:** `/task <screen>` writes `tasks/<screen>-epic.md` from its section below plus the board. Steps are small. Each
   logic step names its first failing test as "given X, should Y".
2. **Plan review:** check the epic against the board (copy, roles, states) and the ops controller (paths, fields, roles).
   Fix findings in the epic. Fredy approves the epic.
3. **Execute:** `/execute` on a `feature/<screen>` branch. RED → GREEN → REFACTOR per step (`swift-tdd` skill). Logic in
   FarmaciaKit, tested with `swift test`. Views stay thin.
4. **Review:** `/tdd-review`, plus the specialist skills (`swiftui-pro`, `swift-concurrency-pro`, `swiftui-performance`
   for lists). Compare a simulator screenshot with the board in the same role and state.
5. **Fix:** fix every finding with its own test where it's logic. Re-run the review until it's clean.
6. **Report** in `tasks/ios-handoff.md`: what changed, what was tested, what wasn't. Merge needs Fredy's OK.

A screen is done when: every board state it covers renders (by role, empty, loading, error, offline where it applies),
`swift test` and the app build pass, the critical flows it touches were smoked in the simulator, and `graphify update .` ran.

## Rules every screen follows

- **Copy:** Spanish from the board, word for word. If a board's text is wrong for real data, fix the board first (in
  `~/dev/farmacia-design`), then the app.
- **Roles:** what a role sees comes from the API's `@Roles` and the board. Never show a button the API will refuse.
  The role is the one at the store in session (`currentLocation.role`).
- **Store in session:** every list, alert and movement is for the store in session. Other stores appear only where a
  board says so (Existencias por sucursal, Comparar).
- **Colors:** tokens from `docs/design/tokens.json` (S0). Money is `ink`. `ok`/`low`/`out` are state only, and always
  come with words or a glyph.
- **Numbers on screen add up.** Totals are sums of the rows shown, in `Decimal`, the same way the API rounds.
- **Dates:** `LocalDay` for `YYYY-MM-DD`, `Expiry` for lot dates, Mexico City clock.
- **Errors:** by `code` (`NetworkError.from`), never by message text. Spanish API messages are shown as they come.
- **Unknown enum values** decode to `.unknown` (as `AdjustmentType` does), so a new server value never breaks a list.
- **Board comments can be stale.** Check paths against the ops controllers. Known: `GET /inventory/expenses/summary` is
  really `GET /expenses/summary/report`; Sugerencias says "O7 not built yet" (it's live); MovTienda says
  `receivedBy` is an id (the list also returns `receivedByName`); Nómina's rounding note predates C5.

## Order

S0 comes first: every screen sits inside it. After that the order is Fredy's call. The proposal below groups the
screens by who uses them daily. ✅ = the backend has everything. ⚠️ = mostly ready, one gap. ⛔ = blocked on ops.

| # | Screen (board) | Replaces in the app today | Backend |
|---|---|---|---|
| S0 | App shell: tokens, 5 tabs by role, store switcher | `MainTabView`, `DesignSystem.swift` | ✅ |
| **Track A: the counter (every role, every day)** | | | |
| S1 | Productos · búsqueda (`Productos`) | `ProductsView` | ✅ |
| S2 | Detalle de producto (`Main`) | `ProductDetailView` + cards | ✅ |
| S3 | Escanear: consultar, recibir, contar (`Escanear`, `NotFound`) | `BarcodeScannerView`, `ScanFlowSheet` | ✅ |
| S4 | Recibir inventario (`Recibir`) | `ReceiveInventoryFormView` | ✅ |
| S5 | Ajustar inventario (`Ajustar`) | `AdjustmentFormView` | ✅ |
| S6 | Editar precio (`Precio`) | `EditPriceView` | ✅ |
| S7 | Costos y proveedores (`Proveedores`) | `CostSupplierSheet` | ✅ |
| S8 | Movimientos de un producto (`Movimientos`) | `ProductActivityFullView` | ✅ |
| S9 | Lotes (`Lotes`) | `ProductLotsSection`, `BatchDetailView` | ✅ |
| **Track B: alerts and stock between stores (owner, manager)** | | | |
| S10 | Alertas tab (`Alertas`) | `AlertsView` | ✅ |
| S11 | Por pedir (`PorPedir`) | — (new) | ✅ |
| S12 | Sugerencias para pausar (`Sugerencias`) | — (new) | ✅ |
| S13 | Inventario tab (`Inventario`) | — (new tab) | ✅ |
| S14 | Traspasar (`Traspasar`) | `TransfersView`, `TransferProductSheet` | ✅ |
| S15 | Para traspasar (`ParaTraspasar`) | — (new) | ✅ |
| S16 | Traspaso en camino (`EnCamino`) | part of `TransfersView` | ✅ |
| S17 | Abrir caja (`AbrirCaja`) | — (new) | ✅ |
| S18 | Sueltos vinculados (`Sueltos`) | `SueltosView` | ✅ |
| S19 | Movimientos de la sucursal (`MovTienda`) | `GlobalActivityHistoryView` | ✅ |
| **Track C: money (owner, manager, accountant)** | | | |
| S20 | Más tab (`Mas`) | `MoreView` | ✅ |
| S21 | Gastos: por pagar, por mes (`Gastos`) | `ExpensesView` | ✅ |
| S22 | Nuevo gasto (`GastoNuevo`) | `ExpenseFormView` | ✅ |
| S23 | Gastos recurrentes (`Recurrentes`) | — (new) | ✅ |
| S24 | Nómina (`Nomina`) | `PayrollView` | ✅ |
| S25 | Widget y avisos locales (`Widget`) | — (new extension) | ✅ |
| S26 | Reportes (`Reportes`) | `ReportsView` | ✅ |
| S27 | Resultados por sucursal (`Resultados`) | `ProfitLossReportView` | ⚠️ accountant scope (ops 19) |
| S28 | Resultados · detalle (`ResultadosDetalle`) | COGS, margin, impact, expense reports | ⚠️ ops 16, 17 |
| S29 | Valor del inventario (`Valuacion`) | `ValuationReportView` | ✅ |
| S30 | Recepciones (`Recepciones`) | `ReceivingSummaryReportView` | ⚠️ ops 17 |
| S31 | Horas pico (`HorasPico`) | `BusyHoursViews` | ✅ |
| S32 | Inicio (`Inicio`) | `DashboardView` | ✅ (needs S27, S29, S30, S34) |
| **Track D: setup and admin (owner)** | | | |
| S33 | Ajustes (`Ajustes`) | `SettingsView` | ✅ |
| S34 | Configurar sucursal (`Configurar`) | — (new) | ✅ |
| S35 | Empleados (`Empleados`) | `EmployeesView` | ⛔ ops 14, 15 |
| S36 | Bienvenida por rol (`Bienvenida`) | — (new) | ✅ |
| S37 | Nuevo producto (`NewProduct`) | `CreateProductView` | ⚠️ check brand names, description |
| S38 | Editar producto (`Editar`) | — (new) | ⛔ ops 21 |

The `ComoFunciona` board is a pattern, not a screen: the sheet ships with the first screen that links to it (S12, S15,
S32 or S33, whichever comes first).

**Fredy decided (2026-11-25):** S0, then Track C (S21 → S22 → S23 → S24 → S25). The expense, payroll and pending-bill
work just merged on the server, and no screen uses it yet. The order after Track C is still open.

## Screen specs

Each section is the input for that screen's `/task`. Endpoints are the ops paths on main. "Logic" is what goes into
FarmaciaKit with tests. Copy, layout and states come from the board.

### S0. App shell
Full epic: `tasks/app-shell-epic.md`.

### S1. Productos · búsqueda
- **Who:** every role. Margen bajo chip and the Menor margen sort: owner and manager only. Cashier: no costs.
- **Data:** `GET /products?locationId&filter&q&page` (filters `outOfStock`, `lowStock`, `paused`, `lowMargin`,
  `outAlert`, `lowAlert`), `GET /products/counts`, `GET /inventory/aging/expiring?includeExpired=true` (Vencidos, Por
  vencer), aging at-risk (Sin venta en 90 días), `GET /products/sync` (offline cache), `GET /inventory/stock-alert-settings`
  (`lowMarginPct` for the Margen bajo explanation).
- **Logic:** chip set by role; headline and context line per chip (`headline`/`context` on the board); "Relevancia"
  sort per chip; search over name, base, tags, sustancia, category, supplier and attributes, digits match the barcode;
  branch stock line tone.
- **Done when:** each chip's headline, context line and order match the board for the same data.

### S2. Detalle de producto
- **Who:** every role. Costs, margin and supplier blocks: owner and manager. Cashier read-only.
- **Data:** `GET /products/:id?locationId`, `GET /products/:id/stock` (every store, quantities only), lots
  (`GET /inventory/lots`), `GET /products/:id/suppliers`, cost history, adjustments and receivings by product.
- **Logic:** margin under the store's `lowMarginPct`; stale price (unchanged 6+ months while cost rose, never with the
  low-margin warning); expiry state from the lot that expires first; at most 3 lots, expandable; name built from
  captured fields, migrated products keep their full name.

### S3. Escanear (consultar, recibir, contar) and producto no encontrado
- **Who:** cashier only consults (`ScanMode.effective`). Recibir and Contar: owner and manager; Contar while a count is open.
- **Entry modes (fixed per entry):** Productos → Consultar; Inventario › Recibir → Recibir; Conteo inicial → Contar.
- **Data:** exact search by SKU or barcode, `POST /inventory/receive`, stock-count entries, `GET /transfers/suggestions`
  for what was just received.
- **Not found:** cashier sees "Pídele al encargado que lo dé de alta"; owner and manager go to Nuevo producto.

### S4. Recibir inventario
- **Who:** owner, manager. **Data:** `POST /inventory/receive` (lot, expiry, supplier, cost), suppliers.
- **Logic:** existing `ReceivingDraft`, `ReceivingCost`, `ReceivingPrice`; repeat warning; lot and expiry capture.

### S5. Ajustar inventario
- **Who:** owner, manager. **Data:** `/inventory/adjustments/*`.
- **Logic:** removals always take the oldest-received lot first (FIFO; no lot field on adjustments), cost at FIFO,
  `TRANSIT_LOSS` labelled "Pérdida en tránsito".

### S6. Editar precio · S7. Costos y proveedores
- **Who:** price: owner for every store, manager for their store (`PATCH /products/:id/price`). Suppliers and costs:
  owner and manager; cashier never sees costs.

### S8. Movimientos de un producto · S9. Lotes
- **Data:** adjustments and receivings by product, `GET /inventory/lots`, `GET /inventory/reports/batch/:id`.
- **Logic:** "fix cost" (`POST /inventory/receive/:id/cost`) is owner only; the manager sees the cost, not the button.

### S10. Alertas tab
- **Who:** every role; cashier sees the alerting products and expiry, no costs, no ordering.
- **Data:** `GET /products/counts` (`outAlert`, `lowStock`, `lowMargin`, `paused`), expiring list, `GET
  /inventory/aging/signals` (Dinero detenido: CRITICAL/HIGH first, then cash at risk; `actionCodes`), `GET
  /inventory/pause-suggestions?limit=1` → `totalCount`, `GET /inventory/break-bulk/automatic?since` (Ventas sin suelto
  count that clears).
- **Logic:** each list opens inside Alertas, never jumps to Productos.

### S11. Por pedir
- **Who:** owner, manager. **Data:** `GET /inventory/purchase-needs?locationId`, stock-alert settings.
- **Logic:** two row shapes: a store that buys (`needHere`, `forOthers[]`, `toOrderTotal` → "12 para aquí + 1 para
  Lolita") and a store supplied by another (`need`, `receivingSends`, `receivingOrders` → "Lolita envía 8 · pide 2").
  Order: out of stock, then lost sales a day, then name (the API's order; keep it).

### S12. Sugerencias para pausar
- **Who:** owner, manager. **Data:** `GET /inventory/pause-suggestions?page&limit=50` (`totalCount`, `hasMore`),
  dismiss, `POST /products/pause` (bulk, all or nothing).
- **Logic:** reason lines are `PauseSuggestion.reasonText`, word for word; nothing is paused without confirming.

### S13. Inventario tab
- **Who:** owner, manager (the tab doesn't exist for cashier and accountant).
- **Data:** shipments in transit, transfer suggestions count, active stock count, recent receivings and adjustments.
- **Logic:** receipts by the same person, supplier and store less than 30 min apart are one row (also used by S19).

### S14. Traspasar · S15. Para traspasar · S16. Traspaso en camino
- **Who:** owner, manager with access to the origin.
- **Data:** `POST /transfers/batch` (once per request, all or nothing, "received on send" or "confirm on arrival"),
  `GET /transfers/suggestions?fromLocationId&toLocationId&productIds` (≤ 200 ids), `GET /transfers/shipments`,
  `POST /transfers/shipments/:id/receive` (shortfall becomes `TRANSIT_LOSS` at the origin), `shippedByName`.
- **Logic:** suggestion rows (`suggested`, `originalSuggested` when capped, `blocked.EXPIRED_FIRST`, `skipped` reasons).

### S17. Abrir caja · S18. Sueltos vinculados
- **Data:** break-bulk (manual open), `GET /inventory/break-bulk/automatic` (`opened`/`covered`), `GET
  /products/loose-links`, `PATCH /products/:id/loose-link` (per store; loops refused by the API).

### S19. Movimientos de la sucursal
- **Data:** `GET /inventory/receive/location/:id` (with `receivedByName`), `GET /inventory/adjustments/location/:id`,
  `GET /transfers/shipments`. Same 30-minute grouping as S13.

### S20. Más tab
- **Logic:** rows by role (Dinero: gastos and nómina for owner, manager, accountant; Reportes per report roles; cashier
  sees the "Como cajera ves…" footer).

### S21. Gastos (por pagar, por mes)
Full epic: `tasks/gastos-epic.md` (approved 2026-11-26, D1–D8). Boards `Gastos` (canvas Version 284) and `GastoNuevo` copied.
Ops asks 22–24 posted 2026-11-26. Fredy decided (2026-11-26): S21 goes without board images, like S0 (the canvas render in the cloud workspace is blocked by its safety check).
- **Who:** owner, manager (own store), accountant. General expenses: owner and accountant (`scope=general`).
- **Data:** `GET /expenses/upcoming?locationId&days` (`payrollUnavailable`, `hasPayments`, `amountIsEstimate`,
  `autoPaid`, `overdue`), `POST /expenses/upcoming/:id/pay` (`periodStart`/`periodEnd` for bills, `people[]`,
  `includeOtherStores`, `clientRequestId`), `GET /expenses?startDate&endDate` (period overlap), `GET
  /expenses/summary/report` (`byMonth`, shares).
- **Logic:** payroll week in progress shows "Se paga al cerrar el domingo" with no Pagar (the API also refuses: 400 "La
  semana todavía no termina"); Square down → one "Nómina no disponible" notice with Reintentar, payroll rows "No
  disponible" and out of the totals ("$10,869.00 + nómina"), rows with `hasPayments` say "Ya tiene pagos · se confirma
  cuando vuelva Square"; VARIES estimate "~$1,450 · estimado de los últimos 3 recibos" or "sin estimado"; "Periodo del
  recibo" editable, filled with the default; month shares add up to the cent (same split as D8).

### S22. Nuevo gasto
- **Data:** `POST /expenses` (`locationId: null` = general, owner and accountant only; `periodStart`/`periodEnd`),
  `POST /expenses/payroll` (one expense per store by minutes; shows the person's hours split by store before saving).
- **Logic:** managers don't see "General del negocio"; "Repetir" (recurring) only for owner and accountant.

### S23. Gastos recurrentes
Full epic: `tasks/recurrentes-epic.md` (D1–D12 approved by Fredy 2026-11-30, all as proposed). Board `Recurrentes` re-copied
2026-11-30 at canvas Version 292 (C1–C11 drawn).
- **Who:** edit: owner and accountant. Manager: read only.
- **Data:** `GET|POST /expenses/recurring`, `PUT|DELETE /expenses/recurring/:id`, `GET|PUT /expenses/payroll-config`.
- **Logic:** freq Semanal, Quincenal, Mensual, Cada 2 meses, Anual ↔ WEEKLY…YEARLY; "Cada pago corresponde a" ↔
  `periodRule`; reminder "Sin aviso" = null, else 0/1/3/7; "Se cobra solo" only for FIXED; fixed-salary editor has a
  store picker (`homeLocationId`).

### S24. Nómina
- **Who:** owner, manager (own store), accountant reads. Shift edit/delete: owner, manager.
- **Data:** `GET /labor/team-members` (with assigned locations), `GET /labor/payroll-summary` (`shifts[].cost`,
  `stores[]`, `totalCost`), `GET /labor/active-shifts?locationId` ("En turno ahora"), `PUT|DELETE /labor/shifts/:id`.
- **Logic:** totals are sums of shown rows (shift cents → store → total).
- **Check first:** branch `fix/team-members-manager-scope` (ops, not merged) changes what a manager gets from
  team-members.

### S25. Widget y avisos locales
- **New:** a WidgetKit extension (app group for the last synced Por pagar) and local notifications.
- **Data:** `GET /expenses/upcoming` (the same items as Gastos › Por pagar).
- **Logic:** schedule only the nearest occurrences (iOS keeps at most 64 pending per app); reminder day and time from
  each rule; reschedule after every sync and every payment.

### S26. Reportes · S29. Valor del inventario · S30. Recepciones · S31. Horas pico
- **Who:** valuation: owner, manager, accountant (`inTransitValue` only without `locationId`: owner); receiving-summary
  and busy-hours: owner, manager. Cashier has no Reportes.
- **Data:** `GET /inventory/reports/valuation`, `receiving-summary`, `busy-hours?days=30|90|365|730`.
- **Logic:** "Sin proveedor" always last (S30); the API sends English labels today (ops 17), map them until it changes.

### S27. Resultados por sucursal · S28. Resultados · detalle
- **Who:** owner and accountant see everything. The manager sees sales and margin only (per the board), and
  `profit-loss` refuses managers (`PROFIT_LOSS_ROLES` = owner, accountant): the manager's view must come from
  `dashboard`/`cogs`/`profit-margin`. Settle which in S27's task.
- **Data:** `GET /inventory/reports/profit-loss` per store and without a store (owner): `revenue.yastasServiceRevenue`,
  `operatingExpenses.general`, `pendingExpenses` (always present; `amount: null` = "sin monto"; not in `netProfit`);
  detail from cogs, profit-margin, adjustment-impact, expenses summary.
- **Logic:** every detail adds up to its line; "Falta pagar" card not subtracted; "~ es estimado" only when an estimate
  is on screen; "En pocas palabras" sentence from the totals.
- **Gaps:** Merma by type needs ops 16; "Sin categoría" needs 17 (or the app maps it); the accountant's business total
  depends on Fredy's answer to 19.
- **Already designed:** the E12 work at canvas v279 (Resultados, ResultadosDetalle, Inicio).

### S32. Inicio
- **Who:** the board is the owner's summary. **Fredy decided (2026-11-25):** every role gets Inicio, scoped to the
  store. Manager: the same board for their store, without the setup checklist. Cashier and accountant: a trimmed
  version. Which cards the trimmed version keeps is settled in S32's task, with Fredy.
- **Data:** dashboard, valuation, receiving-summary, `GET /store-setup/checklist` (owner; card hidden at `done ===
  total`), profit-loss `pendingExpenses`.

### S33. Ajustes · S34. Configurar sucursal
- **Data:** `GET|PATCH /inventory/stock-alert-settings` (owner PATCH; manager GET own store), `receivingReviewed`,
  `lowMarginPct` (1–60, default 20), `GET /store-setup/checklist`.
- **Logic:** "Quién recibe" is one choice for the business: PATCH both stores' `receivingLocationId`; confirming without
  a change marks it reviewed; "Revisado · 23 nov" when `by` is null.

### S35. Empleados
- **Blocked:** ops 14 (link to the Square team member, suggested match) and 15 (manager unlock scope).
- **Data:** `GET /employees`, PIN set and unlock, assignments.

### S36. Bienvenida por rol
- Shown once per person per phone, after the first PIN login. Local flag (UserDefaults per employee id). No API.

### S37. Nuevo producto · S38. Editar producto
- **S37 check first:** the board captures "Marcas conocidas", "Vía" and a description; confirm where each is stored
  (`POST /products` takes `description`, but `Product` has no description column).
- **S38 blocked:** ops 21 (product update, several barcodes, merge, archive).

## Ops coverage (checked 2026-11-25 against farmacia-ops main 8f78719)

**Posted to ops 2026-11-25 (Fredy OK'd):** items 14–18, 20, 21 and the unmerged branch, in
`farmacia-ops/tasks/inventory-handoff.md`. Fredy then answered 19 and C5 (yes to both: the accountant reads the whole business, P&L,
`inTransitValue` and payroll for every store, like the owner); posted the same day.

Everything in the handoff up to the 2026-11-25 merge is built and merged to main (ops' last message says the Railway
deploy of 8f78719 was starting; its result isn't in the handoff yet): transit loss, `shippedByName`, break-bulk
`since`, payroll per store, team-member locations, active shifts, `lowMarginPct`, expense periods and general expenses,
payroll split, recurring expenses with upcoming/pay/auto-pay and the three payroll fixes, `pendingExpenses`, the setup
checklist and the receiving reviewed mark, purchase needs, transfer suggestions and pause suggestions.

**Asked and never answered or built:**
- **14** Link an employee to a Square team member (`Employee.squareTeamMemberId`). Blocks S35.
- **15** Manager PIN unlock: `POST /employees/:id/pin/reset-lockout` still has no store or role check (a manager can unlock
  anyone). Security fix. Blocks S35.
- **16** `adjustment-impact`: per type `lossCost`/`gainCost`, `summary.recovered`/`summary.shrinkage` computed like P&L.
  Needed by S28's Merma detail.
- **17** English labels: `categoryName: 'Uncategorized'` (cogs), `supplierName: 'No Supplier'` (two places) and
  `'Unknown'` (receiving). Needed by S28, S30.
- **18** `unmatchedCustomRevenue` on cogs (optional).
- **19** Accountant scope: whole-business P&L and valuation's `inTransitValue`. Fredy hasn't decided.
- **20** Reports use the role at the current store; a manager who is a cashier at the other store can read its reports.
  Unanswered.
- **C5 question:** should the accountant see payroll for every store? Unanswered.

**Never asked (from the canvas):**
- **21** Editar producto has no backend: no product update (name parts, category and subcategory, description, SKU), one
  `gtin` per product (the board has a main code, extra codes and "ya no llega" codes), no merge of duplicates, no archive.
  The ops "Product Barcode" epic's "Edit SKU and Barcode" part is still planned.

**Repo notes:**
- Branch `fix/team-members-manager-scope` (79abd75, 9d52be4) is built and not merged. It isn't in the handoff.
- ops `plan.md` still shows Product Barcode as 📋, though barcode matching and import shipped.
