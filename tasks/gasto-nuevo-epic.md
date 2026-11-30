# Epic S22: Nuevo gasto

**Branch:** `feature/gasto-nuevo` (from `main` after S21). **Plan:** `tasks/canvas-plan.md` § S22.
**Board:** `docs/design/boards/GastoNuevo.dc.html`.
**Status:** 🚧 built, in review. Steps 1–8 ✅ and the first review's fixes are in (`2771a02`). This epic was written
after the build (2026-11-30): the D3–D7 decision texts weren't saved anywhere in the repo, so they're reconstructed
below from the code and its comments.

Goal: Gastos' "+" opens the Nuevo gasto sheet (`GastoNuevoView`) instead of the old `ExpenseFormView`. Every word,
number and request body comes from FarmaciaKit; the view model only does the network calls and the save order.

## Decisions (as built)

- **Roles:** "General del negocio" (`locationId: null`) and "Se repite" are for owners and accountants only, never for
  payroll. Payroll always books to the store where the work was done.
- **D3. Fixed salaries:** owners and accountants read `GET /expenses/payroll-config` to know who has a fixed salary. A
  manager can't read it, so the server decides for fixed salaries then.
- **D4. Reminder:** an owed one-off gets one local notification, the chosen number of days before the due date at 9:00
  Mexico City (default 1 día antes).
- **D5. Month:** the expense counts in its date's month unless another is picked (3 before, 2 after), sent as
  `periodStart`/`periodEnd`. Payroll counts in its week, and the month isn't chosen.
- **D6. Se repite:** create the rule first (`POST /expenses/recurring`), then, if paid, book the payment as the rule's
  occurrence when the date is one of its due dates, else as a plain expense. Owed: the rule alone, its first
  occurrence is the bill. The rule call has no `clientRequestId`, so the created rule is kept and a retry only redoes
  the payment. If the payment fails, the rule stays and the bill can be paid from Por pagar. Offline, Se repite is
  turned off by the draft (`repeatPlan == nil`) and a footnote says so; the expense alone is saved.
- **D7. La última vez:** the newest paid expense of the type (this store or general) fills an empty amount, vendor and
  description and shows a hint.
- **Payroll:** only closed weeks (`PayrollWeeks.closed`). The person's Square minutes are split by store. A week already
  in Por pagar is paid there (`.occurrence`) instead of booked again. Payroll is always paid, and needs a connection.
- **Offline:** a plain expense goes to the offline queue (`POST /expenses` is replay-safe by `clientRequestId`); the
  button reads "Guardar en el teléfono".

## Steps

1. ✅ `ExpenseDraft`: summary, save label, roles, amount (`37744c5`).
2. ✅ Month menu, hint and period (`5122be6`).
3. ✅ `POST /expenses` and `/expenses/payroll` request bodies (`be80766`).
4. ✅ `PayrollEntry`: lines, route, split, bodies (`40dc5e7`).
5. ✅ Se repite: `RecurrenceDates.dueDates` port, rule body, `RepeatPlan` (`68965f4`).
6. ✅ La última vez: hint, chip, fill-if-empty, query (`00f2034`).
7. ✅ API client: createExpense, payroll, recurring rule, lastExpense, teamMembers, payrollSummary, with decode tests
   (`3f28d33`, `20eaae0`, `eae7497`, merged `78e7214`).
8. ✅ The sheet: closed payroll weeks, summary input (unknown Square location), reminder menu, save toast (`3878a4b`),
   then it replaces the create form from Gastos' "+" (`4efc705`).
9. ✅ Review fixes: payroll stays paid, switching away from payroll clears the person's pay, the team loads once
   (`2771a02`).
10. ✅ Review 2026-11-30 (farmacia-ios-79): with Se repite, a payment queued offline after the rule was created said
    "the payment wasn't registered, pay it from Por pagar", which invites paying twice. It now shows
    `GastoNuevoToast.queuedAfterRule` (test-first). This epic and the README entry were added.

## Open

- [x] Ops dependencies: `GET /expenses/payroll-config`, `GET payroll-summary`, `POST /expenses/recurring` and
  `POST /expenses/payroll` are on ops main `eed7254` (deployed 2026-11-30 19:08 UTC, with ask 25). The app doesn't
  send `locationId` (`payrollRequest` leaves it nil), so it books every store's hours, which is what the sheet shows.
- [ ] Ask 25 (optional, waiting on Fredy): send `locationId` for a one-store manager and drop D3 (the server now books a
  fixed salary whole at the home store). New server answers to show as they come: 403 "No tienes acceso a esta
  sucursal", 404 "Sucursal no encontrada", 400 "locationId debe ser texto".
- [x] Review 2026-11-30 (dev-20): a payroll 409 ("Ya se le pagó a … por un periodo que se cruza", "Este pago ya se
  registró") was treated as "Este gasto ya se registró." and closed the sheet. Both payroll routes (occurrence pay and
  `POST /expenses/payroll`) replay with 200, so a payroll 409 is a real conflict; it now shows the server's message
  (test-first). A plain `POST /expenses` 409 isn't a retry either: an identical replay comes back 200, so a 409 is
  the same `clientRequestId` with another amount, type or store (saved once, then the form changed). It now says "Ya se
  guardó un gasto con otros datos (monto, tipo o sucursal). Revísalo en Gastos antes de guardar otra vez." and keeps
  the sheet open (`GastoNuevoSave.message`). No 409 in Nuevo gasto counts as saved.
- [ ] S21, found in the same review (not S22): `GastosViewModel.swift:223` (the Por pagar pay sheet) treats any 409 on
  `POST /expenses/upcoming/:id/pay` as "it went through the first time". That endpoint replays with 200 (ops
  `recurring-expense.service.ts` `payUpcoming`), so a 409 there is someone else's payment or a period clash, and the
  sheet hides who paid. Fix test-first in its own branch.
- [ ] Simulator smoke (owner, manager, accountant): a paid one-off, an owed one with a reminder, Se repite paid on a
  due date and on another day, payroll for a week in Por pagar and for one that isn't, and offline save. Include Se
  repite paid on a day that isn't a due date with the network dropped after the rule saves: the toast should read
  "Se agregó a Recurrentes. El pago se envía cuando vuelva la señal" (the unit test only guards the string; the
  routing lives in the view model).
- [ ] Reviewer approval, then merge to `main`.
