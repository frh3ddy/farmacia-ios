# Epic S21: Gastos (por pagar, por mes)

**Branch:** `feature/gastos` (from `main` after S0 merges). **Plan:** `tasks/canvas-plan.md` § S21.
**Board:** `docs/design/boards/Gastos.dc.html` (states: mes, pagar renta, pagar luz (variable), pagar nómina, pagado,
nómina no disponible, sin recurrentes; roles: dueño, contador, encargado · 2 sucursales, encargado · solo Oriente). Board PNGs
would go in `docs/design/boards/Gastos/`; Fredy decided S21 goes without them (2026-11-26).
**API:** farmacia-ops main `8f78719`: `expense.controller.ts`, `recurring-expense.controller.ts` /
`recurring-expense.service.ts` (`upcoming`, `pay`, `pending`), `expense-period.ts` (D8 split).
**Status:** approved 2026-11-26. Fredy approved D1–D8 as proposed. Board fixes C1–C2 are on the canvas (Version 284).
No board images (Fredy, 2026-11-26): check screenshots against the board source. Start after S0 merges.

Goal: `ExpensesView` becomes the Gastos board. Top: **Por pagar**, the store's recurring bills and payroll due now,
each paid with one tap. Below: one **month** of expenses (by the period they cover, not the day paid), with paid and
owed totals, type chips and the rows. Everything is for the store in session.

## Who sees what

| | Dueño | Contador | Encargado (2 stores) | Encargado (1 store) |
|---|---|---|---|---|
| Por pagar, Pagar, month list | ✓ | ✓ (D6) | ✓ own store | ✓ own store |
| Payroll "También ganó … en {otra}" switch | ✓ | ✓ | ✓ (has the other store) | ✗ (403 on the other store) |
| General rows / "Aparte: … generales" sentence / "Ver" | ✓ | ✓ | ✗ (D6) | ✗ |
| Delete an expense (swipe) | ✓ | ✓ | ✗ (API: owner, accountant) | ✗ |

Cashier never reaches Gastos (Más hides it; the API refuses it).

## Decisions (Fredy approved all as proposed, 2026-11-26)

- **D1. Payroll rate and other-store pay.** The pay sheet shows "35:01 h en Oriente · $25.00 por hora" and the switch
  "También ganó $174.17 en Farmacia Lolita (6:58 h)". `GET /expenses/upcoming` gives each person only this store's
  `minutes` and `amount`: no rate, nothing from the other store. *Proposal:* ask ops (new item 22) to add `rate` and
  `otherStores[] {locationId, minutes, amount}` to each payroll person in `/upcoming`, only for stores the caller can
  access. Until it ships, the sheet shows hours without the rate and no switch (pay sends `includeOtherStores: false`).
  *Alternative:* the app calls `GET /labor/payroll-summary` once per person when the sheet opens (4–6 calls; the
  manager has to call per store).
- **D2. Who paid, in month rows** ("· 16 nov · Dolores"). `GET /expenses` returns `createdBy` (an id), no name.
  *Proposal:* ask ops (item 23) for `createdByName`, like `receivedByName`. Until then the meta leaves the name out.
- **D3. "Recordarme mañana".** The toast promises "Te recordamos {nombre} mañana a las 9:00 a.m.". *Proposal:* hide the
  item on this phone until tomorrow 9:00 and schedule one local notification at 9:00 (asks for notification permission
  the first time). S25 later takes it over in its scheduler. *Alternative:* hide only, and change the copy until S25.
- **D4. Toast after paying.** The board has two versions: the "pagado" state ("Renta de diciembre pagada: $8,500.00.
  Cuenta en los resultados de diciembre, aunque la pagaste en noviembre. La de enero vence el 1 ene; te avisamos el 29
  dic.") and the one the Pagar button writes ("{nombre} pagado: $X. Ya está en gastos de {sucursal} · {meses}.").
  *Proposal:* use the second everywhere (it only needs what the sheet knows); Cowork changes the board's "pagado" state.
- **D5. Links to screens that don't exist yet.** "+" opens today's `ExpenseFormView` until S22. "Recurrentes" is hidden
  until S23. A month row opens today's `ExpenseDetailView` (there's no detail board). "Ver" opens today's
  `ProfitLossReportView` until S27.
- **D6. Roles the board doesn't draw.** Contador gets the Dueño view (your C5/19 answer). The encargado never sees general
  rows, the "Aparte: … generales" sentence or "Ver" (`scope=general` and `profit-loss` refuse managers); the board shows
  the general row in every role, so Cowork fixes the board.
- **D7. "Falta pagar del mes" and the payroll week in progress.** The board leaves this week's payroll (23 – 29 nov,
  an estimate) out of November's "Falta pagar". The P&L's `pendingExpenses` counts it. *Proposal:* follow the P&L (unpaid
  expenses' share of the month + every unpaid occurrence whose period overlaps the month, its share), so Gastos and
  Resultados show the same number; the amount gets "~" when it includes an estimate.
- **D8. General recurring bills.** `/upcoming` for the store doesn't include general rules (contador, software), so today
  nobody can pay them from the app. *Proposal:* for owner and accountant, Por pagar also lists `scope=general`
  occurrences, after the store's, with the general icon tint and meta "Del negocio"; the header total counts them.
  *Alternative:* leave them to S23 (Recurrentes).

## Board fixes (Cowork)

Done on the canvas, Version 284 (2026-11-26); `docs/design/boards/Gastos.dc.html` is the updated copy.
- **C1.** The luz row says "Cada 2 meses" (was "Bimestral").
- **C2.** D4: one toast, "Pagaste {nombre}: $X. Ya está en gastos de {sucursal} · {mes}." (the old "{nombre} pagado" was wrong for feminine names like Renta); with the other store: "Pagaste {nombre}: $X. $A quedan en gastos de {sucursal} y $B en los de {otra}."; general: "… Ya está en los gastos generales del negocio · {mes}." D6: a "contador" role is on the board; the encargado sees no general row, no "Se ven en Reportes › Resultados." and no "Ver". D8: Por pagar shows "Contador · general" (Mensual · día 10 · Del negocio, general tint) for dueño and contador; its sheet says "· gasto general del negocio".

## Rules from the board (no decision needed)

- **Por pagar is always "now".** It doesn't follow the month arrows. `GET /expenses/upcoming?locationId&days=30`.
- **When line** (tone by days to `dueDate`, store clock): overdue → "Venció hace N días · {d mmm}" in `out`; today →
  "Vence hoy" in `low`; 1 → "Vence mañana · {fecha}"; 2–3 days `low`, later `muted` → "Vence en N días · {fecha}"; auto
  → "Se cobra el {fecha}". `{fecha}` has the weekday for 1–9 days ahead ("miércoles 25 nov"), else "5 dic" (as drawn;
  the board shows weekdays at 2, 7, 8 days and none at −3, 12).
- **Right side of a row**, one of: Pagar; "Pago automático" (`autoPaid` and not more than 7 days overdue; past 7 days it
  gets Pagar, meta adds "· no se cobró solo"); "Se paga al cerrar el domingo" (payroll with `amountIsEstimate`, the week
  isn't over; the API refuses it with 400 "La semana todavía no termina"); nothing (payroll while Square is down).
- **Amounts:** FIXED as is; VARIES "~$1,450.00", or "Sin estimado" (muted, like "No disponible") when `amount` is null;
  payroll estimate "~"; payroll while Square is down "No disponible".
- **Meta:** `{frecuencia} · día N` (or `· lunes`) `· {vendor}`; VARIES adds "· estimado de los últimos 3 recibos";
  autoPaid adds "· domiciliado"; payroll "Semanal · lunes · N personas" (+ "· estimado"), and while Square is down
  "Semanal · lunes · sin las horas de Square". Frequency and day come from `GET /expenses/recurring` by `ruleId`.
- **Payroll sub-lines:** one per person, "{nombre corto} · 35:01 h" or "· fijo", amount right.
- **Square down** (`payrollUnavailable`): one card "Nómina no disponible" / "No pudimos leer las horas de Square. Los
  demás gastos sí están al día." with Reintentar (refetches). Payroll rows say "No disponible" and stay out of the totals;
  the header total ends "+ nómina". A payroll row with `hasPayments` adds "Ya tiene pagos · se confirma cuando vuelva
  Square" (plan; not drawn).
- **Header:** "Por pagar" cap, rule, "{n} · {total}" (+ " + nómina"). Empty (no recurring rules at all): the "Agrega tus
  gastos fijos" card (links to Recurrentes after S23; until then not tappable).
- **Month:** "Noviembre 2026" with arrows; next is disabled at the current month. `GET /expenses?locationId&startDate&
  endDate` (period overlap). Each row's amount is **its share of the month** (D8 split, step 2). Payroll is one expense
  per person: group by store and period into one row "Nómina de {sucursal} · 9 – 15 nov", meta "N personas · {pagado}",
  amount = sum of shares. A share that isn't the whole amount: meta "De $4,088.49 · … · aquí cuenta 1 de sus 7 días"
  (payroll, days) or "… 1 de sus 3 meses" (bills). Status "Pagado" (`ok`) or "Por pagar" (`low`); recurring icon when
  `recurringExpenseId`.
- **Totals card:** "Gastos de {mes} pagados" = paid shares of this store's rows (not general, not counted in another
  month) and "{n} gastos"; "Falta pagar del mes" in `low` (D7) and "{n} gastos de {mes}" or "· nómina sin monto".
- **General sentence** (owner, accountant): "Aparte: $2,500.00 en gastos generales del negocio (no cuentan en lo que deja
  {sucursal}). … Se ven en Reportes › Resultados. Ver". The general rows come from a second call with `scope=general`.
- **Chips:** Todos, Nómina, Renta, Servicios, Otros, each with its count in the month. Servicios = UTILITIES; Otros =
  everything else. Empty: "Nada registrado en {mes} con este filtro."
- **Pay sheet** (title "Pagar {renta}" / "Pagar nómina", sub "{nombre} · gasto de {sucursal}" + "· venció el {fecha}"):
  - FIXED: Monto (read only), "Corresponde a" + hint ("Se paga por adelantado: cuenta en diciembre" for a month after
    the payment, "El mes del servicio" otherwise), "Pagado el" (date, default today, not after today), "Referencia"
    (optional). Button "Marcar pagado · $8,500.00".
  - VARIES: Monto input, note "El monto cambia cada recibo. Escribe el del recibo: el estimado (~$1,450) sale de los
    últimos 3 pagos." Button "Escribe el monto del recibo" (disabled) → "Marcar pagado · $X".
  - Bill (`periodRule` BILL_MONTHS): "Periodo del recibo" with Del / Al (editable dates), filled with the occurrence's
    `periodStart`/`periodEnd`; the link toggles "Cambiar a las del recibo" / "Usar el de siempre"; hint "Se reparte igual
    entre septiembre y octubre: $725.00 cada mes con el estimado." (shares, D8). Sends `periodStart`/`periodEnd` only
    when changed.
  - Payroll: one checkbox row per person (name, facts, amount), the other-store switch (D1), the note "Por horas: turnos
    en {sucursal} del 16 al 22 nov × tarifa. Sueldo fijo: el monto acordado. Se registra un gasto por persona y por
    sucursal, pagado hoy. Revisar turnos" (links to Nómina; today's `PayrollView` until S24). Button "Pagar a 4 ·
    $4,004.60 (incl. $174.17 de Lolita)" or "Elige a quién pagas" (disabled). Sends `people[]` of the checked ones.
  - "Recordarme mañana" (D3). Cancelar closes.
- **Pay request:** `POST /expenses/upcoming/:id/pay` with `date`, `amount` (VARIES), `reference`, period, `people`,
  `includeOtherStores`, and a `clientRequestId` made once per sheet opening (a retry after a timeout replays, never
  books twice). 409 "Este pago ya se registró" → refetch and show it as paid. Errors in Spanish as the API sends them.
  Pay needs a connection (no offline queue in S21).

## Steps

Logic in FarmaciaKit, RED → GREEN → REFACTOR (`cd FarmaciaKit && swift test --filter …`). "Today" is injected.

1. **Models (FarmaciaKit).** `ExpenseType` with `.unknown`; `ExpenseRecord` (`locationId` optional: general expenses
   have none, and today's `Expense` fails to decode them), `amount` as `Decimal` from the API string, `periodStart`/
   `periodEnd` as `LocalDay?`, `teamMemberId`, `recurringExpenseId`, `occurrenceDate`, `isPaid`. `UpcomingExpense`
   (`kind` FIXED/VARIES/PAYROLL/`.unknown`, `amount: Decimal?`, `amountIsEstimate`, `autoPaid`, `overdue`,
   `periodStart/End`, `payroll: [PayrollPerson]?`, `hasPayments`, `remind`) and the response's `payrollUnavailable`.
   `RecurringRule` (id, freq, dayOfMonth, weekday, periodRule, vendor). Fixtures copied from real ops responses.
   - given a general expense (`locationId: null`), should decode with no store
   - given kind `"QUARTERLY"` or type `"FUEL"`, should decode `.unknown` instead of failing
   - given a payroll occurrence while Square is down, should decode `amount` nil, `payroll` nil, `hasPayments`
2. **Month share (FarmaciaKit).** Port `expense-period.ts` as `ExpenseShare.share(_:in:)`: payroll by days, other types
   by month weight, largest remainder, whole cents. Copy the cases from ops `expense-period.spec.ts`.
   - given $4,088.49 payroll 26 oct – 1 nov, November should get $584.07 (1 of 7 days) and the parts add up
   - given a $1,450 bill 1 sep – 31 oct, should be $725.00 each month; given $100 over 3 months, $33.34 + $33.33 + $33.33
   - given an expense with no period, should count whole on its paid day
3. **Por pagar rows (FarmaciaKit).** `DueRow.make(_:rule:today:unavailable:)` → when text and tone, amount text, meta,
   action (`.pay`, `.auto`, `.closesSunday`, `.none`), sub-lines. Board cases at today = 23 nov:
   - given agua due 20 nov, should be "Venció hace 3 días · 20 nov", tone out, Pagar
   - given internet autoPaid due 5 dic, should be "Se cobra el 5 dic", "Pago automático"; given it 8 days overdue,
     should get Pagar and meta "… · no se cobró solo"
   - given payroll 23 – 29 nov with `amountIsEstimate`, should be "~$1,154.17", `.closesSunday`, no Pagar
   - given `payrollUnavailable`, payroll should be "No disponible", action none, meta "… sin las horas de Square"
   - given VARIES with amount nil, should be "Sin estimado"
4. **Por pagar header (FarmaciaKit).** Count, total (estimates included, unavailable payroll left out, "+ nómina"),
   empty state, D8 ordering if approved.
   - given the board's six items, header should be "6 · $…" matching the sum of shown amounts
5. **Month view (FarmaciaKit).** `ExpenseMonth.make(expenses:general:upcoming:month:today:)` → rows (payroll grouped),
   chips with counts, filtered rows, paid total and count, owed total (D7), general sentence, next-month enabled.
   - given three payroll expenses of the same store and week, should be one row "Nómina de Oriente · 9 – 15 nov · 3
     personas" with the sum of their shares
   - given the board's November, paid total should be the sum of shown paid rows (store only), in `Decimal`
   - given an expense paid in November for December, should be out of November's total and in the sentence
     "Pagado por adelantado: … que cuentan en diciembre."
   - given the current month, next should be disabled
6. **Pay draft (FarmaciaKit).** `PayDraft` per kind: button label and enabled state, bill period default and toggle,
   split hint, payroll checked people and total, request body, `clientRequestId` stable for the draft.
   - given VARIES with no amount typed, label "Escribe el monto del recibo", disabled
   - given the bill period unchanged, body should have no `periodStart`/`periodEnd`
   - given payroll with Jaquelín unchecked, body `people` should list the other three and the label "Pagar a 3 · …"
   - given a retry of the same draft, `clientRequestId` should be the same
7. **Snooze (FarmaciaKit + app, D3).** `Snoozes` keyed by occurrence id, until tomorrow 9:00 store clock.
   - given an occurrence snoozed today, should be hidden until 9:00 tomorrow, then shown
8. **API (app).** Endpoints: `upcoming` (`locationId`, `scope`, `days`), `payOccurrence`, `listExpenses` with
   `startDate`/`endDate`/`scope`, `recurringRules`. Decode with step 1's models.
9. **Views (app).** `GastosView` replaces `ExpensesView` at the same entry in Más: nav (back, "+", Recurrentes per D5),
   title and store line "Lo que registres aquí es gasto de {sucursal}.", toast (D4), Por pagar card, Square notice,
   month card, chips, rows, pay sheet (`.sheet`, medium/large detents, no tab bar). Loading, error with Reintentar,
   empty states. Pull to refresh; after a payment refetch Por pagar and the month. Colors and numbers per S0 tokens.
10. **Simulator smoke** (owner, manager with one store, accountant; light and dark): pay a FIXED bill, a VARIES bill
    with a changed period, and a closed payroll week; see each move to the month list with the right share; the week in
    progress has no Pagar; with Square down (stub) the notice and "No disponible" show. Check screenshots against the board source
    (`docs/design/boards/Gastos.dc.html`, same `rol` and `estado`) and `tokens.json`; list in the report anything you
    couldn't check that way.
11. `graphify update .`, `/tdd-review`, `swiftui-pro`, `swift-concurrency-pro` (the pay call and refetch), fix the
    findings, report in `tasks/ios-handoff.md`.

## Not in this epic

- Nuevo gasto (S22), Recurrentes and the payroll config (S23), Nómina (S24), widget and reminders (S25), Resultados (S27).
- Offline payments. Editing an expense beyond today's `ExpenseDetailView`.
