# Resultados and its detail, from their boards

Boards: `docs/design/boards/Resultados.dc.html`, `ResultadosDetalle.dc.html`. Started 2026-12-24. Branch `feature/resultados-board`.
Replaces `ProfitLossReportView`; the detail covers COGS, margin, adjustment impact and expense summary.

## Rules

From the boards (design confirmed them from the code, 2026-12-24):
- Comparar: a column per store. Ventas, Costo de lo vendido, Ganancia en mercancía, Comisiones Yastás, Merma, Gastos de la
  sucursal, Lo que deja la sucursal. % is over that store's sales.
- Store view: the same lines with bars, each expense on its own line. Then Todo el negocio and Falta pagar (never subtracted).
- En pocas palabras: sentences built from the numbers; "La mayor diferencia es" from 1.5 points.
- Detail tabs: Ventas y costo (categoría, producto), Ganancia (producto with Dejan más / Menor margen, día), Merma (tipo,
  producto), Gastos (tipo, mes). Every detail adds up to its line. Yastás and Lo que deja open nothing.
- Accountant: like the owner, but merma's detail is closed (the server also refuses it). Reads the whole business without a
  store; a single store only where they are assigned.
- Manager: own store, goods only (`cogs`, `adjustment-impact`): product sales, cost, profit on goods, merma, what's left of goods.
- Square down: payroll "No disponible", with Reintentar in the app.

From Fredy's earlier decisions, over the board:
- The period is Inicio's strip and arrows, and opens on the period chosen there. The board only has month arrows.
- Managers never see expenses, net profit, unpaid bills or Ganancia del negocio.

Not on the board, chosen here:
- One store: no Comparar. Three or more: one column each, scrolling sideways.
- No sales: the "de cada $100" sentences and the % are left out (the board divides by zero).
- A store that loses money: red instead of green, "De cada $100 que vende, pierde $X."
- One store fails to load: its column says so, with Reintentar, and no sentence or total uses it.

## Fredy's answers (2026-12-24)

- Falta pagar only on Mes.
- "Ver resultados" opens the store you're in; "Ganancia del negocio" opens Comparar.
- Costo, Margen, Impacto de ajustes and Resumen de gastos leave the Reportes menu, and Resultados gets "Otras fechas" for any
  range of dates.

## Steps (tests first)

- [x] 1. `StoreResult`: lines, percentages and what the store leaves; no sales, losses, returns.
- [x] 2. `ResultsReading`: En pocas palabras for Comparar, one store and the manager.
- [x] 3. The Resultados screen: strip, views by role, Todo el negocio, Falta pagar, states.
- [x] 4. `ResultDetail`: rows, tabs, sorting, "y N más" and the sum that matches the line.
- [x] 5. The detail screen.
- [x] 6. Reportes menu, README, checks in the simulator, reviewer.

## Built differently from the board, or left out

- Unpaid bills are the profit report's own (`pendingExpenses`) for the same days as the figures, not the whole calendar month.
- "La mayor diferencia está en…" instead of "es…", so it reads right with every expense.
- The detail opens a product, or Gastos, only for the store you're in: those screens show the session's store.
- After the review of e3cfc38: a gap in Ganancia names its cause only when the cost matches; the sum shows only under the list it
  adds up; merma that turned up reads "recuperó"; only a line that goes the same way as the gap explains it; "después de gastos
  generales" only when the list is the whole business; Falta pagar says its amounts are the part up to today.
- The low margin is the default 20%, not the store's own limit from Ajustes (`ResultDetail.lowMargin`).
- [x] Merma by type opens Movimientos at that kind (owner and manager, current store). Movimientos goes back 30 days, so an
  earlier period has no link. By product, a row still opens the product. Ganancia opens Alertas' low margin list.
- Two ranges with the same days (today and this week, on a Monday) keep the figures (`ResultsRange.hasSameDays`).
- [ ] Not seen on screen: Falta pagar with bills, Square down, a store that fails to load, manager and accountant.
