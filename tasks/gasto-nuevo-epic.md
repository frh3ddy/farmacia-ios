# Epic S22: Nuevo gasto

**Branch:** `feature/gasto-nuevo` (merged). **Plan:** `tasks/canvas-plan.md` § S22.
**Board:** `docs/design/boards/GastoNuevo.dc.html` (states: vacío, insumos pagado, por pagar, nómina, se repite, general,
renta de diciembre, sin conexión; roles: dueño, contador, encargado).
**Status:** ✅ built and merged (`afbc9bc`), ask 25 adopted (`acee142`). Fredy approved D1–D8 exactly as proposed on
2026-11-28. The decision texts below are the original plan (restored 2026-12-01 from an untracked copy in the main
checkout); "As built" after them records what changed since, mainly ops ask 25.

Goal: the "+" in Gastos opens this sheet instead of the old `ExpenseFormView`. One screen records any expense that isn't
merchandise: amount first, type chips, whose expense it is (this store or the whole business), paid or still owed, the
month it counts in, details, and for owner and accountant an optional "Se repite" that also creates the recurring rule.
Payroll picks a person and fills the amount from their Square hours. Every word, number and request body comes from
FarmaciaKit; the view model only does the network calls and the save order.

## Who sees what

| | Dueño | Contador | Encargado |
|---|---|---|---|
| Nuevo gasto for the store in session | ✓ | ✓ | ✓ |
| "De {sucursal}" / "General del negocio" switch | ✓ | ✓ | ✗ (only the hint "Es gasto de {sucursal}…"; API: general is owner, accountant) |
| "Se repite" card | ✓ | ✓ | ✗ (API: `POST /expenses/recurring` is owner, accountant) |
| Payroll type | ✓ | ✓ | ✓ own store (D2) |

Cashier never reaches it (Gastos is hidden; `POST /expenses` refuses the role). Contador = Dueño view (S21 D6).

## What the API did when planned (ops main 8f78719; see "As built" for ask 25)

- **`POST /expenses`**: `locationId` left out = session store, `null` = general (403 "Solo el dueño o el contador pueden
  ver gastos generales" for a manager); `type` one of the 12 `ExpenseType`s; `amount` a JSON number > 0 (400 "El monto
  del gasto debe ser un número mayor que cero"); `date` (the day it was paid); `periodStart`/`periodEnd` both or
  neither (400s in Spanish); `isPaid` (default true), `paidAt`, `description`, `vendor`, `reference`, `notes`;
  `clientRequestId` (replay returns the same row; it's already in `OfflineReplay`'s replay-safe list).
  **No due date and no reminder field**, and unpaid one-off expenses never appear in `GET /expenses/upcoming` (D4).
- **`POST /expenses/payroll`**: `teamMemberId`, `periodStart`, `periodEnd` (required), `amount` (the person's **total**),
  `date`, `reference`, `clientRequestId`. The server reads the person's Square minutes at **every** store for the period,
  splits `amount` by minutes into one PAYROLL expense per store, and 403s ("No tienes acceso a esta sucursal") if the
  caller can't access one of them. No description, vendor or notes. **No double-pay check** (pay occurrence has one;
  this doesn't), no "week not over" check, and a FIXED-salary person is split by minutes too, or refused with 400 "Sin
  horas registradas en el periodo" when they have no shifts (D1–D3).
- **`POST /expenses/recurring`** (owner, accountant): `name` required, `type`, `kind` FIXED/VARIES/PAYROLL, `amount`
  (FIXED), `freq` WEEKLY/BIWEEKLY/MONTHLY/BIMONTHLY/YEARLY, `dayOfMonth` (1–31) or `weekday` (0–6) for WEEKLY/BIWEEKLY,
  `startDate`, `periodRule` (default DUE_MONTH), `remindDaysBefore` 0/1/3/7 or null, `remindTime` "HH:mm", `vendor`.
  `dueDates` start at `startDate` (a due date on that day counts). **BIWEEKLY is every 14 days on a weekday**, not
  "1 y 15" as the board draws (C1).
- **Payroll paid check** (`/upcoming`): a person counts as paid for a store and week once any PAYROLL expense for them
  at that store overlaps the week, so a payment from this sheet takes them out of Por pagar.
- **`GET /labor/payroll-summary?teamMemberId&startDate&endDate[&locationId]`**: `hourlyRate`, `stores[] {locationId,
  locationName, workedMinutes, cost}`, `totalCost`. The owner gets every store; anyone else gets their current store
  unless they name another they can access (after ops #19 merges, the accountant gets every store too).
- **`GET /labor/team-members`**: every member with `locations[]` (their assigned open stores). Branch
  `fix/team-members-manager-scope` (ops, not merged) changes what a manager gets; filter by the store in the app either way.
- **`GET /expenses/payroll-config`**: owner and accountant only. A manager can't know who has a fixed salary.

## Decisions (approved by Fredy 2026-11-28, D1–D8 as proposed)

- **D1. Payroll for a week that's already in Por pagar.** The board says "Esta semana ya está en Por pagar (Nómina 16 –
  22 nov). Págala desde ahí para no registrarla dos veces." *Proposal:* when `/upcoming` has the store's payroll
  occurrence for that week and the person is in its `payroll[]`, Guardar books it through that occurrence
  (`POST /expenses/upcoming/:id/pay` with `people: [{teamMemberId, amount}]`, `includeOtherStores` per D2). That path has
  the server's double-pay check, pays a fixed salary at the home store and links the row to the rule. The note becomes
  "Esta semana está en Por pagar (Nómina 16 – 22 nov): al guardar se marca pagada ahí." (C2). Only weeks and stores
  with no payroll rule go through `POST /expenses/payroll`. *Alternative:* keep the board: note plus "Ir a Por pagar",
  and Guardar disabled for that person and week.
- **D2. Payroll amount and the other store.** The board shows Jaquelín's Oriente part ($875.43) in Monto and "+ $174.17
  por 6:58 h en Farmacia Lolita: se registra en Lolita". `POST /expenses/payroll` takes the total and splits it by
  minutes. *Proposal:* Monto is what she's paid for the week, all the stores the caller can see ($1,049.60); the calc box
  shows each store's line ("35:01 h en Oriente × $25.00 · $875.43", "6:58 h en Farmacia Lolita · $174.17 · se registra
  en Lolita"), and the save summary says "$875.43 en Oriente y $174.17 en Lolita" (re-split by minutes if Monto is
  edited, same `split` as the server) (C3). A manager with one store only sees this store's hours (payroll-summary is
  scoped), so for a person who also worked elsewhere the server refuses with 403; the app shows the API's message.
  Fix it at the source with ops item 25 below. Through the D1 path, the switch "También ganó … en {otra}" works as in
  S21 (`includeOtherStores`; the amounts come from ops #22 `otherStores`, built on `feature/gastos-asks`, not merged:
  until it merges the switch is hidden, as in S21).
- **D3. Fixed salaries outside Por pagar.** `POST /expenses/payroll` splits a fixed salary by minutes, or refuses it with
  no shifts, and a manager can't read payroll-config. *Proposal:* a FIXED person (from payroll-config, owner and
  accountant) with no Por pagar week shows "Sueldo fijo: págalo desde Gastos › Por pagar" and can't be saved here until
  ops item 25 ships. For a manager, every person goes through payroll-summary; a fixed person with no shifts gets the
  server's 400 in Spanish. *Alternative:* book a fixed salary as a plain `POST /expenses` PAYROLL with `teamMemberId`
  missing (then `/upcoming` doesn't see it paid: double pay risk). Not recommended.
- **D4. "Por pagar" one-off expenses.** The board says "Vence el lun 30 nov", "Recordarme 1 día antes, 9:00 a.m." and
  "Aparece en Gastos › Por pagar hasta que lo marques pagado". The API has no due date, no reminder, and `/upcoming`
  doesn't list one-offs. *Proposal:* `isPaid: false`, `date` = the due date; it shows in the month list as "Por pagar"
  and in "Falta pagar del mes" (S21 D7); the reminder is one local notification on this phone, the day before at 9:00
  (same mechanism as S21 D3, S25 takes it over). Copy becomes "Aparece en el mes como Por pagar hasta que lo marques
  pagado." (C4). *Alternative:* ask ops to list unpaid one-offs in `/upcoming` (id `expense:<id>`, pay = `PUT` with
  `isPaid`), then the board copy stays.
- **D5. "Corresponde a".** The board cycles Noviembre / Diciembre / Octubre. *Proposal:* a menu with the date's month
  (default), the 3 before and the 2 after. Sends `periodStart`/`periodEnd` (first and last day) only when it isn't the
  date's month; otherwise no period (the API counts it on the date, same month). Hints as drawn ("El mes en el que se
  usó o se consumió" / "Pagado antes: cuenta en {mes}, no en {mes del pago}" / "Pagado tarde: cuenta en el mes que se
  usó"). Payroll: the week, read only, "La semana 16 – 22 nov".
- **D6. "Se repite".** *Proposal:* creates a FIXED rule (amount = Monto; VARIES and auto-pay stay in S23): `name` = "Qué
  fue" or the type label, `vendor` = "A quién", `freq` from the chips, `dayOfMonth` (or `weekday` for Semanal and
  Quincenal) defaulting to the date's, `startDate` = the date, `periodRule` DUE_MONTH, `remindDaysBefore` 3 and
  `remindTime` "09:00" (menu: Sin aviso, El mismo día, 1, 3, 7 días antes). Then:
  - paid, and the date is one of the rule's due dates → book it as that occurrence (`POST /expenses/upcoming/
    {ruleId}:{date}/pay` with `amount`, `date`, `reference`, the period) so it's linked and doesn't show again in Por pagar;
  - paid, and the date isn't a due date → `POST /expenses` as usual; the rule's first occurrence is the next due date;
  - por pagar → only the rule, starting on the due date (its first occurrence is the bill in Por pagar).
  If the second call fails after the rule was created, the sheet says so and the occurrence stays in Por pagar to pay
  from there. Needs a connection (offline: the switch is off and disabled). Quincenal = BIWEEKLY: "Cada {día}" every 2
  weeks (C1). *Alternative:* create only the rule here and leave the payment to Por pagar.
- **D7. "La última vez".** *Proposal:* when a type is picked, `GET /expenses?locationId&type&isPaid=true&limit=1` (or `scope=general`; `isPaid=true` so a bill still owed with a
  later date isn't taken as the last one; the list is newest `date` first)
  gives the hint "La última vez: $8,500.00 a Sr. Jiménez" and the chip "Usar $8,500.00"; "Qué fue" and "A quién" are
  filled from it only if still empty. No last one: "Escribe cuánto fue". Payroll: "Calculado de Square · cámbialo si
  pagaste distinto".
- **D8. Offline.** A plain expense is queued (`POST /expenses` is replay-safe): banner "Sin conexión. Se guarda en este
  teléfono…", button "Guardar en el teléfono". *Proposal:* payroll can't be saved offline (it needs Square's hours and
  the D1 path); the note becomes "Sin conexión no se pueden leer los turnos de Square. Guarda la nómina cuando vuelva la
  señal." (C5) and the button is disabled. "Se repite" is off offline (D6). "La última vez" is skipped offline.
  *Alternative:* queue `POST /expenses/payroll` with a hand-typed amount (the server is idempotent by
  `clientRequestId`, but has no double-pay check until ops 25).

**Ops ask 25 (Fredy OK'd, sent 2026-11-28 to `farmacia-ops/tasks/inventory-handoff.md`):** `POST /expenses/payroll` should (a) refuse a person already paid at a store for
an overlapping period with 409, like pay does; (b) take an optional `locationId` to book only that store's minutes
(amount = that store's part), so a one-store manager can pay; (c) book a FIXED person at their home store, not by
minutes. None of it blocks S22: D1–D3 say what the app does until then.

## As built (changes since approval)

- **D2 and D3 changed with ops ask 25** (`eed7254`, `d531d22`): see the D3 and "Who pays which stores" bullets below. The D3 block ("Sueldo
  fijo: págalo desde Gastos › Por pagar") is gone, and ask 25's double-pay 409 (a) is shown, never treated as saved.
- **Roles:** "General del negocio" (`locationId: null`) and "Se repite" are for owners and accountants only, never for
  payroll. Payroll always books to the store where the work was done (a fixed salary: its home store).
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
- [x] A manager with two or more stores paying a FIXED person from a store that isn't the home store got the server's
  400 "se paga ahí". Fredy chose the ops fix: ops `c099483` (live 2026-12-01) books a FIXED person at home whatever
  `locationId` is sent; a payer who can't reach home gets 403 (the app's "No tienes acceso a la sucursal donde se
  registra este pago…"). Both payroll toasts (Nuevo gasto and Por pagar) now name the store(s) from the response
  rows, "otra sucursal" when unknown (`fix/payroll-toast-home-store`, implementer + reviewer agents).
- [ ] Medium (dev-20, known limitation, kept by Fredy 2026-11-30): a manager can't read payroll-config, so a FIXED
  person looks like HOURS and the sheet pre-fills hours × rate (often $0 for fixed staff who don't clock in); whatever
  the manager types is booked whole at home as the salary. Fredy chose not to expose salary mode to managers for now.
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
- [x] Ops sends `code: CLIENT_REQUEST_ID_REUSED` on every reused-request 409 (`c099483`, live 2026-12-01), so the
  app's Spanish texts for it now show.
- [ ] Simulator smoke (owner, manager, accountant): a paid one-off, an owed one with a reminder, Se repite paid on a
  due date and on another day, payroll for a week in Por pagar and for one that isn't, and offline save. Include Se
  repite paid on a day that isn't a due date with the network dropped after the rule saves: the toast should read
  "Se agregó a Recurrentes. El pago se envía cuando vuelva la señal" (the unit test only guards the string; the
  routing lives in the view model).
- [ ] Reviewer approval, then merge to `main`.
