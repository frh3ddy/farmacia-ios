# Inicio from its board

**Status:** design was asked on 2026-12-24 for the logic, the states, the roles and the flow. Nothing built yet.
Board: `docs/design/boards/Inicio.dc.html`. Screen: `DashboardView`. Part of S32 in `canvas-plan.md`.

## Already decided by Fredy
- Every role gets Inicio, for the store in session. The manager gets the owner's board without Configurar; cashier and
  accountant get a trimmed one (2026-11-25).

## What the server gives (read 2026-12-24)
- `GET /inventory/reports/dashboard`, by default this month so far. `operatingExpenses` and `netProfit` only for owner
  and accountant; the cashier gets it without costs.
- Net profit = gross − expenses − merma + Yastás, as the board. `ProfitLossLines` already adds the rows up.
- "Faltan por pagar": `pendingExpenses` on `GET /inventory/reports/profit-loss` (owner and accountant).
- Ganancia del negocio: `profit-loss` without a store.
- `valuation`: owner, manager, accountant. `receiving-summary`: owner, manager.
- `GET /store-setup/checklist`: owner only.

## Open
- [ ] The manager can't get expenses or net profit from the server, so "the same board" can't show Lo que deja,
  Gastos de la sucursal, Faltan por pagar or Ganancia del negocio. Ask Fredy.
- [ ] The board drops today's period picker, units sold and number of sales, receivings, adjustments, and Horas pico.
  Ask Fredy before removing any.
- [ ] Which cards the cashier and the accountant keep. Ask Fredy with design's proposal.
- [ ] Resultados, Valuacion and Configurar have no board in our copy (asked design).
