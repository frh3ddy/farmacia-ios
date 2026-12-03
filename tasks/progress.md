# farmacia-ios — Progress as of 2026-11-28

## Repository state

- **main:** `3ac28fe` (S21 Gastos merged, all tests pass)
- **Swift test suite:** 1318 tests on `feature/gasto-nuevo`; main had 1239 before S22 work started.
- **Active worktree:** `.claude/worktrees/s22` → `feature/gasto-nuevo` (15 commits ahead of main, not pushed, not merged)
- **Active background work (not merged):** `feature/gasto-nuevo` (S22 built, waiting for smoke); `feature/payroll-expense-guards` (ops ask 25, being built)

---

## Sprints done and merged to main

| # | Screen | Branch merged | Smoke | Notes |
|---|---|---|---|---|
| S0 | App shell | merged | — | Tab bar, roles, auth |
| S21 | Gastos (Por pagar, Por mes) | `3ac28fe` | ✓ screenshots in repo | All roles and states; payroll weeks, VARIES, overdue, Square-down notice |

---

## S22 — Nuevo gasto (built, not merged)

**Branch:** `feature/gasto-nuevo` · **Worktree:** `.claude/worktrees/s22`
**Base:** `main` at `3ac28fe` · **Commits:** 15

### What was built

| Step | Commit | Description |
|---|---|---|
| 1 | `37744c5` | `ExpenseDraft` — summary, label, roles, amount |
| 2 | `5122be6` | Month menu, hint and period |
| 3 | `be80766` | POST /expenses and /expenses/payroll request bodies |
| 4 | `40dc5e7` | `PayrollEntry` — lines, route, split, bodies |
| 5 | `68965f4` | "Se repite" — `dueDates` port, rule body, save plan |
| 6 | `00f2034` | "La última vez" — hint, chip, fill-if-empty, query |
| 7 | `20eaae0` + `3f28d33` | API client — createExpense, payroll, recurring rule, lastExpense, teamMembers, payrollSummary; decode tests |
| 7 cleanup | `eae7497` | Drop duplicate body structs |
| 7+6 merge | `4e07730` + `78e7214` | Merge steps 1–6 and step 7 side branches |
| S22 cleanup | `cfe84d1` | Drop duplicate `ExpenseQuery.last` |
| 8a | `3878a4b` | Closed payroll weeks (Semana menu), unknown-Square-location display, Recordarme/Aviso menu, save toast — written TDD (red then green) |
| 8 | `4efc705` | `GastoNuevoView` + `GastoNuevoViewModel`; Gastos' "+" opens it; editing still uses `ExpenseFormView` |
| Review fixes | `2771a02` | Switching away from Nómina no longer keeps the person's pay; payroll draft can't be left "por pagar"; team list loads once |

### Save paths

- **Payroll, week already in Por pagar (D1):** `POST /expenses/upcoming/:id/pay` with `people: [{teamMemberId, amount}]`. The server's double-pay check applies. The note is "Esta semana está en Por pagar: al guardar se marca pagada ahí."
- **Payroll, week not in Por pagar:** `POST /expenses/payroll` (total amount; server splits by minutes per store).
- **Fixed-salary person outside Por pagar (D3):** blocked in the app — "Sueldo fijo: págalo desde Gastos › Por pagar". Will unblock when ops ask 25 merges.
- **Por pagar one-off (D4):** `POST /expenses` with `isPaid: false`, `date` = due date. One local notification at 9:00 Mexico City.
- **"Se repite" (D6):** `POST /expenses/recurring` first, then pay the occurrence or a plain expense. `POST /expenses/recurring` has no `clientRequestId`, so the sheet keeps the created rule and a retry only redoes the payment. If the payment fails, the user is told the rule was saved and to pay from Por pagar.
- **Offline plain expense (D8):** queued by the existing offline queue; toast "Se envía cuando vuelva la señal". Payroll blocked offline (needs Square hours).

### What was not done

- **Step 9 — Simulator smoke:** the app installs and reaches the login screen on iPhone 17 simulator, but it cannot be tapped from this session (Simulator.app not at the standard path; XcodeBuildMCP not connected). None of the epic's step 9 cases has been run: Insumos paid, Mantenimiento por pagar, renta de diciembre, general for Contador, Servicios that repeats, payroll in and out of Por pagar, offline replay.
- **Screenshot comparison with the board:** board layout was followed by reading `GastoNuevo.dc.html` v286; no pixel comparison was done.
- **Steps 1–6 TDD discipline:** the worker wrote tests alongside the code rather than red first. Tests pass and cover all cases the epic names, but none was observed failing before the code was written.

### Kept on purpose (review notes)

- `Task {}` in the save button — the sheet stays up and shows a spinner while saving.
- `@EnvironmentObject` for `AuthManager` — consistent with the rest of the app.
- Private `FlowLayout` for type chips — no equivalent in SwiftUI stdlib for this target.

### To merge

Needs Fredy: run step 9 smoke (or connect XcodeBuildMCP), then merge OK.

---

## S23 — Gastos recurrentes (epic drafted, not started)

**Epic:** `tasks/recurrentes-epic.md` (draft 2026-11-28, D1–D12 for Fredy's decision)
**Board:** `Recurrentes` canvas v286 copied 2026-11-28
**Status:** waiting for Fredy to approve the D1–D12 decisions before building starts.

---

## Ops dependency map

| Ops branch / ask | Status | Unblocks |
|---|---|---|
| `feature/gastos-asks` (#22 `rate`+`otherStores`, #23 `createdByName`, #24 `/expenses/pending`) | Built, not merged | S22 D2 "also earned at other store" switch (currently hidden as in S21) |
| `feature/accountant-whole-business` (#19 accountant payroll-summary covers all stores) | Built, not merged | S22 D2 calc box shows all stores for accountant |
| `fix/team-members-manager-scope` (manager's team-members trimmed to their stores) | Built, not merged | S22 D2 manager view correctness; S24 |
| Ops ask 25 (manager payroll blocked at API level) | Being built on `feature/payroll-expense-guards` | S22 D3 unblock: drops the in-app fixed-salary guard once it merges |
| **14** Square team member link | Never asked to build | S35 Empleados |
| **15** Manager PIN unlock scope check | Never asked to build | S35 Empleados |
| **16** `adjustment-impact` per type | Never asked to build | S28 Merma detail |
| **17** English labels mapped to Spanish | Never asked to build | S28, S30 |
| **21** Product edit / barcode / merge / archive | Never asked to build | S38 Editar producto |

---

## Remaining canvas screens (not started)

| # | Screen | Notes |
|---|---|---|
| S24 | Nómina | Requires `fix/team-members-manager-scope` on ops |
| S25 | Widget y avisos locales | WidgetKit extension + local notifications; replaces S22/S21 reminder impl |
| S26 | Reportes (Valor, Recepciones, Horas pico) | English-label mapping until ops 17 merges |
| S27–S28 | Resultados por sucursal / Detalle | Manager view from dashboard/cogs/profit-margin (not profit-loss); blocked on ops 16/17 for Merma detail |
| S29 | Valor del inventario | — |
| S30 | Recepciones | — |
| S31 | Horas pico | — |
| S32 | Inicio | Every role; cashier/accountant trimmed version TBD with Fredy |
| S33–S34 | Ajustes / Configurar sucursal | — |
| S35 | Empleados | Blocked on ops 14 and 15 |
| S36 | Bienvenida por rol | Local flag; no API |
| S37–S38 | Nuevo / Editar producto | S38 blocked on ops 21 |

---

## Open questions for Fredy

1. **S22 step 9:** Fredy is connecting XcodeBuildMCP (2026-11-30) so the iOS session runs the smoke; then merge OK for `feature/gasto-nuevo`.
2. ~~**S23 D1–D12**~~ approved 2026-11-30 (all as proposed); board at canvas Version 292. S23 starts after S22 merges.
3. **Ops asks 14, 15, 16, 17, 21:** still unasked / unanswered — needed for S35, S28, S30, S38.
4. **Ops branches not merged:** `feature/gastos-asks`, `feature/accountant-whole-business`, `fix/team-members-manager-scope` — give merge OK to each when ready.
5. **S32 Inicio trimmed view:** which cards the cashier and accountant see — settle in S32's task.
