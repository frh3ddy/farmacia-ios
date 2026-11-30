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
- **D3. Fixed salaries (since ask 25):** no longer blocked. Owners and accountants read `GET /expenses/payroll-config`
  (`PayrollConfigInput(rows:)`: FIXED with a home store); a fixed person is one line "Sueldo fijo · $X · se registra en
  <home>", the amount filled from `fixedAmount` (payroll is always weekly, Fredy 2026-11-30, so that's one week), and
  no `locationId` is sent: the server books it whole at home. A manager can't read the config, so the server decides.
- **Who pays which stores (ask 25):** the owner pays every store the person worked (no `locationId`). A manager or
  accountant pays only the session store's share and sends its `locationId`, because `GET /labor/payroll-summary`
  only shows non-owners this store (Fredy approved accountants too, 2026-11-30). A payroll 403 (no access to the
  booking store) reads "No tienes acceso a la sucursal donde se registra este pago. Pídele al dueño que lo registre."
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
  `POST /expenses/payroll` are on ops main (ask 25 `eed7254`, follow-ups `d531d22`, both deployed 2026-11-30).
- [x] Ask 25 adopted (`feature/payroll-ask25`, built by the implementer agent, checked by the reviewer agent): D3
  dropped, `locationId` for non-owners, fixed salaries booked at home; the sheet's lines and total match what the server
  books (`PayrollEntry.make(role:)`, `storesText`). An accountant's sheet used to show one store's total that the
  server then split across stores; that's fixed by the same rule.
- [ ] A manager with two or more stores paying a FIXED person from a store that isn't the home store gets the server's
  400 "<name> tiene sueldo fijo en <home>; se paga ahí" (they must switch store). Options sent to farmacia-ops-07 and
  Fredy: leave it; ops books FIXED at home when the payer can reach it; or managers can see who is fixed.
- [ ] Medium (dev-20, known limitation): a manager can't read payroll-config, so a FIXED person looks like HOURS and the
  sheet pre-fills hours × rate (often $0 for fixed staff who don't clock in). At their home store the server books that
  typed amount whole as the salary. Fix later: ops adds the person's mode (and fixed amount) to payroll-summary, which
  managers can read; that also solves the two-store manager item above. Needs an ops ask and Fredy's OK.
- [ ] Low (reviewer): payroll-config loads after the team, so picking a fixed person right away (or a failed config
  read) shows them as hours; the server still books at home, only the pre-filled amount is off.
- [ ] Simulator check (local API): manager paying a two-store person (only this store's line, request has
  `locationId`); owner paying a two-store person (split summary, no `locationId`); owner paying a fixed person (one
  "Sueldo fijo" line at home); manager paying another store's fixed person (the 403 or 400 text under Guardar).
- [x] Review 2026-11-30 (dev-20): a payroll 409 ("Ya se le pagó a … por un periodo que se cruza", "Este pago ya se
  registró") was treated as "Este gasto ya se registró." and closed the sheet. Both payroll routes (occurrence pay and
  `POST /expenses/payroll`) replay with 200, so a payroll 409 is a real conflict; it now shows the server's message
  (test-first). A plain `POST /expenses` 409 isn't a retry either: an identical replay comes back 200, so a 409 is
  the same `clientRequestId` with another amount, type or store (saved once, then the form changed). It now says "Ya se
  guardó un gasto con otros datos (monto, tipo o sucursal). Revísalo en Gastos antes de guardar otra vez." and keeps
  the sheet open (`GastoNuevoSave.message`). No 409 in Nuevo gasto counts as saved.
- [x] S21, found in the same review (not S22): the Por pagar pay sheet treated any 409 on
  `POST /expenses/upcoming/:id/pay` as "it went through the first time". That endpoint replays with 200, so a 409 is
  someone else's payment or a period clash. Fixed on `fix/gastos-pay-409` (implementer + reviewer agents): a 409 stops
  and shows the server's Spanish reason (`PayError`), keeping the partial-booking note. The reused-request 409 maps to
  Spanish by code `CLIENT_REQUEST_ID_REUSED` (`PayError.reused`, `GastoNuevoSave.message` / `.repeating`).
- [ ] Ops: send `code: CLIENT_REQUEST_ID_REUSED` on the reused-request 409 of `payUpcoming`, `POST /expenses` and
  `POST /expenses/payroll` (asked farmacia-ops-07 2026-11-30). Until then that one 409 shows the server's English text.
- [ ] Simulator smoke (owner, manager, accountant): a paid one-off, an owed one with a reminder, Se repite paid on a
  due date and on another day, payroll for a week in Por pagar and for one that isn't, and offline save. Include Se
  repite paid on a day that isn't a due date with the network dropped after the rule saves: the toast should read
  "Se agregó a Recurrentes. El pago se envía cuando vuelva la señal" (the unit test only guards the string; the
  routing lives in the view model).
- [ ] Reviewer approval, then merge to `main`.
