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

## Questions for Fredy

- [ ] Falta pagar only on Mes? A payroll week or a CFE bill has no sensible "today".
- [ ] Which view opens first: from a store's "Ver resultados", that store; from Ganancia del negocio, Comparar? (Board: always Comparar.)
- [ ] Take Costo, Margen, Impacto de ajustes and Resumen de gastos off the Reportes menu? They have free date ranges; the strip doesn't.

## Steps (tests first)

- [ ] 1. `StoreResult`: lines, percentages and what the store leaves; no sales, losses, returns.
- [ ] 2. `ResultsReading`: En pocas palabras for Comparar, one store and the manager.
- [ ] 3. The Resultados screen: strip, views by role, Todo el negocio, Falta pagar, states.
- [ ] 4. `ResultDetail`: rows, tabs, sorting, "y N más" and the sum that matches the line.
- [ ] 5. The detail screen.
- [ ] 6. Reportes menu, README, checks in the simulator by role, reviewer.
