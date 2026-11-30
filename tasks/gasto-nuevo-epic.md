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

- [ ] Ops dependencies: `GET /expenses/payroll-config`, the payroll summary, and `POST /expenses/payroll` with
  `locationId` (ops ask 25). Confirm they're deployed before relying on the payroll path in production.
- [ ] Simulator smoke (owner, manager, accountant): a paid one-off, an owed one with a reminder, Se repite paid on a
  due date and on another day, payroll for a week in Por pagar and for one that isn't, and offline save.
- [ ] Reviewer approval, then merge to `main`.
