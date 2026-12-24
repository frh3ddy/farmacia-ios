# Inicio from its board

**Status:** design was asked on 2026-12-24 for the logic, the states, the roles and the flow. Built so far: the figures of "Lo que deja" (`StoreMonthResult`).
Board: `docs/design/boards/Inicio.dc.html`. Screen: `DashboardView`. Part of S32 in `canvas-plan.md`.

## Already decided by Fredy
- Every role gets Inicio, for the store in session. The manager gets the owner's board without Configurar; cashier and
  accountant get a trimmed one (2026-11-25).
- The manager sees sales, profit on goods, merma and the stock's value; never what the store leaves, its expenses,
  what's unpaid or Ganancia del negocio, as the server already does (2026-12-24, replaces "the same board").
- Horas pico and the number of sales stay on Inicio. The period picker moves to Reportes. Units sold, receivings and
  adjustments leave Inicio (2026-12-24).

## What the server gives (read 2026-12-24)
- `GET /inventory/reports/dashboard`, by default this month so far. `operatingExpenses` and `netProfit` only for owner
  and accountant; the cashier gets it without costs.
- Net profit = gross − expenses − merma + Yastás, as the board. `ProfitLossLines` already adds the rows up.
- "Faltan por pagar": `pendingExpenses` on `GET /inventory/reports/profit-loss` (owner and accountant).
- Ganancia del negocio: `profit-loss` without a store.
- `valuation`: owner, manager, accountant. `receiving-summary`: owner, manager.
- `GET /store-setup/checklist`: owner only.

## Open
- [ ] Which cards the cashier and the accountant keep. Ask Fredy with design's proposal.
- [ ] Resultados, Valuacion and Configurar have no board in our copy (asked design).
- [ ] The manager's merma: the server sends the net figure only with the expenses (asked ops, 2026-12-24).
- [ ] Money expired and expiring within 90 days: a server total, or added up from the lots (asked ops).
