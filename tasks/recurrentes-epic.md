# Epic S23: Gastos recurrentes

**Branch:** `feature/recurrentes` (from `main` after S22 merges: it reuses S22's `dueDates` port and Tipo labels).
**Plan:** `tasks/canvas-plan.md` § S23.
**Board:** `docs/design/boards/Recurrentes.dc.html` (canvas Version 292, 2026-11-30, with C1–C11; states: lista,
nuevo (en blanco), nuevo · renta, editar luz (varía), editar agua (cambia el día), editar gas (en pausa), editar nómina,
vacío, sin conexión; roles: dueño, contador, encargado). No board images: check screenshots
against the board source, like S0, S21 and S22.
**API:** farmacia-ops main `8db5fef` (2026-11-28; `recurring-expense.*`, `recurring-occurrence.ts`, `labor/` and the
schema are unchanged since `8f78719`): `recurring-expense.controller.ts` / `.service.ts` (`GET|POST /expenses/recurring`,
`PUT|DELETE /expenses/recurring/:id`, `GET|PUT /expenses/payroll-config`, `GET /expenses/upcoming`),
`recurring-occurrence.ts` (`dueDates`, `occurrencePeriod`), `labor.controller.ts` (`team-members`, `payroll-summary`).
**Status:** approved by Fredy (2026-11-30): D1–D12 as proposed, no ops asks (26–28 not needed). Board fixes C1–C11 drawn
(canvas Version 292). Steps 1–7 built on `feature/recurrentes` (not committed yet); step 8 (simulator smoke) and step 9 open.

Goal: the "Recurrentes" pill in Gastos and the S21 card "Agrega tus gastos fijos" open this screen. It lists the store's
recurring rules (what, how often, the reminder, the amount and the next due date), and for owner and accountant an editor
sheet to create, change, pause or delete a rule, including the store's payroll rule with each person's pay mode.

## Who sees what

| | Dueño | Contador | Encargado |
|---|---|---|---|
| List of the store's rules | ✓ | ✓ | ✓ read only, with the note "Solo el dueño y el contador cambian los recurrentes…" |
| "Nuevo", editor, pause, delete | ✓ | ✓ | ✗ (API: POST/PUT/DELETE are owner, accountant) |
| General rules (D6) | ✓ | ✓ | ✗ (API: `scope=general` is owner, accountant) |
| Payroll people and pay mode (D7) | ✓ every store | ✓ the stores they can access | ✗ (API: payroll-config is owner, accountant) |

Cashier never reaches it (Gastos is hidden). Tab bar as drawn: five tabs for dueño and encargado, four for contador.

## What the API does (checked on main 8db5fef)

- **`GET /expenses/recurring?locationId`** (owner, manager, accountant): that store's rules only (general rules have
  `locationId: null` and come only with `?scope=general`, owner and accountant). Ordered by `name`. Every field:
  `id, locationId, type, name, vendor, kind, amount (string, FIXED only), freq, dayOfMonth, weekday, startDate,
  periodRule, remindDaysBefore, remindTime, autoPaid, paused, createdBy, createdAt, updatedAt`.
- **`POST /expenses/recurring`** (owner, accountant) checks the whole rule (400s in Spanish): `name`; `type` one of the
  12 `ExpenseType`s (forced to PAYROLL when `kind` is PAYROLL); `kind` FIXED/VARIES/PAYROLL; `amount` > 0 for FIXED and
  **stored as null for VARIES and PAYROLL**; `freq`; `dayOfMonth` 1–31 for MONTHLY/BIMONTHLY/YEARLY (clamped to short
  months) or `weekday` 0–6 for WEEKLY/BIWEEKLY; `startDate` YYYY-MM-DD **required**; `periodRule` (default DUE_MONTH);
  `remindDaysBefore` 0/1/3/7 or null; `remindTime` "HH:mm"; `autoPaid` FIXED only; PAYROLL needs a store.
- **`PUT /expenses/recurring/:id`**: any subset; it's merged with the stored rule and checked as a whole. `null` clears
  (`vendor`, `remindDaysBefore`); `locationId` moves it (access checked). `paused: true` takes the rule **out of
  `/upcoming` entirely** (no Por pagar, no auto-pay), not only its reminders (D4).
- **`DELETE /expenses/recurring/:id`**: the rule goes; its payments stay in Gastos, unlinked.
- **Due dates** (`dueDates`): BIWEEKLY is every 14 days on `weekday`, counted from `startDate` (not "1 y 15").
  BIMONTHLY and YEARLY step from **`startDate`'s month**, so the month a bill falls in comes from `startDate`, not from
  any field. A due date is paid when an expense links to it (`occurrenceDate`). Changing `freq`/`dayOfMonth`/`weekday`
  on an old rule makes every unpaid new-schedule date since `startDate` show as overdue (D2).
- **`GET /expenses/upcoming?locationId&days`** (0–366): unpaid occurrences up to today + days, overdue included, paused
  rules left out. VARIES `amount` is the average of the last 3 payments, or null with none. Payroll weeks only once
  they've started; Square down → `payrollUnavailable`, payroll `amount: null`.
- **`GET /expenses/payroll-config`** (owner, accountant): one row per person who was ever configured: `teamMemberId,
  included (default true), mode HOURS|FIXED, fixedAmount (per pay period), homeLocationId`. **Business-wide, not per
  store or per rule.** A person with no row is included, paid by hours. The accountant sees rows with no home or a home
  they can access.
- **`PUT /expenses/payroll-config`** `[{teamMemberId, included?, mode?, fixedAmount?, homeLocationId?}]`: upserts, fields
  left out keep their value, all rows checked first (FIXED needs `fixedAmount` > 0 and a home); access to the old and the
  new home store.
- **`GET /labor/team-members`**: every member with `locations[]`. **`GET /labor/payroll-summary?teamMemberId&startDate
  &endDate`**: one person per call (`hourlyRate`, `stores[]`, `totalCost`); owner gets every store.

## Decisions (approved by Fredy 2026-11-30, all as proposed)

- **D1. Quincenal.** The board draws "Días 1 y 15"; the API's BIWEEKLY is every 2 weeks on a weekday. *Proposal:* the
  same as S22 C1: "Cada" + "lunes · cada 2 semanas", plus a "Primer pago" date (default the next such weekday) that
  becomes `startDate` (C1).
- **D2. When it falls due (`startDate`).** The board has no start date, but the API needs one, and for Cada 2 meses and
  Anual it picks the months. *Proposal:* Semanal: "Día de pago" (weekday); Quincenal: weekday + "Primer pago"; Mensual:
  "Día del mes" (1–31, hint "En meses más cortos, el último día" for 29–31); Cada 2 meses and Anual: "Próximo pago", a
  date (day and month) that sets both `dayOfMonth` and `startDate` (C2). New rule: `startDate` = the first due date on or
  after today. Editing the schedule of an existing rule: `startDate` = the new first due date on or after today, and if
  `/upcoming` has overdue occurrences of that rule the sheet warns "Tiene {n} pagos vencidos en Por pagar. Al cambiar
  el día dejan de aparecer: págalos antes si ya se pagaron." (n = 1: "Tiene 1 pago vencido en Por pagar. Al cambiar el
  día deja de aparecer: págalo antes si ya se pagó.") Editing anything else doesn't send `startDate`.
  For Semanal and Quincenal bills, "Cada pago corresponde a" offers "Al mes en que vence" (DUE_MONTH) and "A los días
  desde el pago anterior" (BILL_MONTHS, which the API turns into the days since the last due date); "Al mes anterior"
  is for monthly-and-longer only. *Alternative:* ops ask 26: the server keeps the old schedule's unpaid dates when
  the schedule changes.
- **D3. "Varía" has no amount in the API.** The board shows "Estimado $1,450.00" as if typed. VARIES stores
  `amount: null`; the estimate is the last 3 payments' average from `/upcoming`. *Proposal:* the Monto row is read only:
  "Estimado ~$1,450.00 · de los últimos 3 recibos", or "Sin estimado: se calcula con los primeros pagos" (C3); list row
  "~$1,450.00" or "Varía". *Alternative:* ops ask 27: an optional starting estimate on VARIES rules.
- **D4. Pause.** The board's "Pausar avisos" and toast "Sigue en la lista…" read as reminders only; the API's `paused`
  also takes it out of Por pagar and stops auto-pay. *Proposal:* button "Pausar recurrente" with the line "No aparece
  en Por pagar ni te avisa hasta que lo reanudes."; a paused rule shows "· en pausa", the bell line "En pausa: no aparece
  en Por pagar", no "Próximo"; its editor shows "Reanudar" instead (C4). Toasts: "En pausa. Sigue en la lista;
  reanúdalo cuando quieras." / "Reanudado: vuelve a aparecer en Por pagar." (Turning reminders off is "Sin aviso".)
- **D5. The list.** *Proposal:* rows from `GET /expenses/recurring?locationId` (+ D6); "Próximo" from
  `GET /expenses/upcoming?locationId&days=366` (the rule's earliest occurrence: "hoy", "1 dic", "venció 20 nov"; for
  payroll, skip an occurrence whose `payroll` is empty: a week paid today stays listed with no people). With nothing
  usable there, "Próximo" comes from the local `dueDates` port (first due date after today). Order: overdue first, then by next due
  date, then name; paused last. Amount: FIXED `amount`, VARIES D3, payroll "De Square". Rule line as drawn
  ("Mensual · día 1 · domiciliado · Sr. Jiménez"; Quincenal "Quincenal · cada lunes"; Anual "Anual · 25 mar").
  Header "≈ $X al mes": FIXED amounts and VARIES estimates times 52/12 (Semanal), 26/12 (Quincenal), 1, 1/2, 1/12, plus
  the payroll occurrence's amount × 52/12 when `/upcoming` has one; paused and "sin estimado" rules left out; `Decimal`,
  rounded to the cent once at the end. (The board uses 4.33 and 2 for Quincenal: C5.)
- **D6. General rules.** The board lists only "De {sucursal}"; its editor can make a rule general, which then wouldn't
  show anywhere. *Proposal:* for owner and accountant, a second section "Generales del negocio" below "Activos" (same
  rows, its own "≈ al mes", from `scope=general` for both calls). Hidden when empty. Manager: not shown (C6).
- **D7. Payroll people are business-wide.** `included`, `mode`, `fixedAmount` and `homeLocationId` are one row per
  person for both stores: turning Jaquelín off in Oriente's nómina also takes her out of Lolita's. And a person new in
  Square is **included** by default (no config row), while the board says "aparece aquí apagada". *Proposal:* keep one
  row per person and say so: hint under "Por persona" "Estos datos son de la persona y valen para la nómina de las dos
  sucursales."; off = "No se incluye en ninguna nómina"; footer "Si das de alta a alguien en Square, entra por horas
  cuando tenga turnos. Apágala si no se le paga por nómina." Sueldo fijo shows an editable amount ("por semana" for a
  weekly rule, "por quincena" for biweekly) and "Se carga a" with the stores the caller can access (not hard-coded) (C7).
  People listed: team members assigned to this store, plus FIXED people whose home is this store. "Última semana"
  facts and amounts: one `payroll-summary` per person for the last closed week (≈ 5 calls, in parallel). The accountant
  gets only the store in session from payroll-summary until ops #19 (`feature/accountant-whole-business`) merges, so
  "(+6:58 h en Lolita)" shows for the owner only until then. Guardar sends
  `PUT /expenses/payroll-config` with the changed people only, then `PUT` the rule if its schedule or reminder changed;
  if the second call fails the sheet stays open with the API's message (the config is already saved; say so).
  *Alternative:* ops ask 28: per-store `included`, and new people off by default.
- **D8. Manager and empty.** *Proposal:* manager rows aren't buttons (no chevron, no tap). The payroll row's
  "· 4 personas (3 por horas, 1 sueldo fijo)" needs payroll-config, so the manager sees "Semanal · cada lunes" only.
  Empty for a manager (the board shows nothing): card "Todavía no hay gastos recurrentes en {sucursal}." + "Los da de
  alta el dueño o el contador." (C8).
- **D9. "Nuevo" and the quick picks.** The board's "Nuevo" opens the Renta sample. *Proposal:* "Nuevo" opens a blank
  rule (Siempre igual, Mensual, day = today's, Aviso 3 días antes; Guardar disabled until Nombre, Tipo and Monto). The
  empty state's chips prefill (amount always empty): Renta (RENT, FIXED, Mensual día 1, DUE_MONTH), Luz (CFE) (UTILITIES,
  VARIES, Cada 2 meses, BILL_MONTHS, A quién "CFE"), Agua (UTILITIES, FIXED, Mensual), Internet (UTILITIES, FIXED,
  Mensual), Gas (UTILITIES, VARIES, Mensual), Nómina (PAYROLL, Semanal lunes, El mismo día). Tipo menu: S22's labels
  (Renta, Luz, agua, internet, …), not the board's "Servicios" (C9). Choosing Nómina switches to the payroll layout;
  disabled with "Ya hay una nómina en {sucursal}" when the store has one. An existing payroll rule can't change kind,
  and a bill can't become payroll.
- **D10. Reminders.** *Proposal:* chips El mismo día / 1 día antes / 3 días antes / 7 días antes / Sin aviso (S22 C6
  says "7 días antes"; the board "1 semana antes": C10). `remindTime` always "09:00"; "A las 9:00 a.m." is read only.
  Scheduling the notifications is S25; until S25 ships, the save toast is "Cambios guardados." (not "…los avisos que ya
  estaban programados se actualizaron"), and the new-rule toast drops "y te avisaremos antes de que venza". The "Así te
  llega el aviso" preview stays (it's a preview).
- **D11. Delete.** The board deletes on tap. *Proposal:* a confirmation dialog "¿Eliminar {nombre}?" / "Los gastos ya
  pagados se quedan en Gastos." / "Eliminar" (destructive) / "Cancelar". No board change.
- **D12. Offline.** The board has no offline state. *Proposal:* no cache: the list loads with a connection (error +
  Reintentar otherwise). Offline with the list already loaded: "Nuevo", Guardar, Pausar/Reanudar and Eliminar disabled,
  banner "Sin conexión. Los
  recurrentes se cambian cuando vuelva la señal." (C11). No queued writes (a rule edit replayed late could undo a newer
  one). *Alternative:* cache the last list per store, read only.

**Ops asks:** none needed for the proposals. 26–28 only if Fredy picks those alternatives.

## Board fixes (drawn on the canvas, Version 292, 2026-11-30)

- **C1.** D1: Quincenal "Cada lunes · cada 2 semanas" + "Primer pago"; "Próximo: lunes 7 dic".
- **C2.** D2: "Próximo pago" date for Cada 2 meses and Anual; the 29–31 hint; the overdue warning on a schedule change;
  weekly period chips.
- **C3.** D3: read-only estimate for Varía, both copies.
- **C4.** D4: "Pausar recurrente", its line, "Reanudar", the paused row and toasts.
- **C5.** D5: monthly factors 52/12 and 26/12; sample rows in the D5 order.
- **C6.** D6: "Generales del negocio" section with one sample general rule (owner, contador).
- **C7.** D7: payroll hints and off copy, the footer, editable fixed amount, store picker from data.
- **C8.** D8: manager rows without tap, payroll row without the people count, manager empty card.
- **C9.** D9: "Nuevo" blank; Tipo labels from S22.
- **C10.** D10: "7 días antes"; the toasts without the reminder sentence (marked "until S25").
- **C11.** D12: an `estado: sin conexión`.

## Rules from the board (no decision needed)

- **Nav:** back to Gastos, title "Gastos recurrentes", "Nuevo" pill (owner, accountant). Subtitle "De {sucursal} ·
  aparecen en Gastos › Por pagar y te avisan antes de vencer". Pushed screen, tab bar visible.
- **Rows:** icon initials, name, rule line, bell line ("Aviso 3 días antes", "Aviso cuando se cobre" for auto-paid,
  "Sin aviso"), amount (monospaced) and "Próximo: …". Footer "Cada sucursal tiene sus propios recurrentes. Los avisos
  llegan a los teléfonos donde se activaron."
- **Editor sheet** (large detent, no tab bar): "Cancelar" · "Nuevo recurrente" / "Editar recurrente" · "Guardar".
  Nombre, Tipo, A quién (optional; not for payroll), "¿De quién es?" (De {sucursal} / General del negocio; payroll:
  General disabled, "La nómina es de la sucursal donde se trabajó."; store and general hints as drawn), Monto ("Siempre
  igual" / "Varía"; hints as drawn), Se repite (freq chips Semanal, Quincenal, Mensual, Cada 2 meses, Anual ↔
  WEEKLY…YEARLY; "Próximo: {fecha larga}"), "Cada pago corresponde a" (Al mes en que vence / Al mes anterior / A los meses
  del recibo ↔ DUE_MONTH / PREVIOUS_MONTH / BILL_MONTHS, examples as drawn), Recordatorio (D10), "Se cobra solo
  (domiciliado)" for Siempre igual only (switching to Varía turns it off; hints as drawn), the Varía note about the bank,
  the push preview, and for an existing rule Pausar/Reanudar and "Eliminar recurrente" with "Los gastos ya pagados se
  quedan en Gastos."
- **Payroll editor:** "Por persona" with "≈ $X por semana · N personas" (the people included here, sums of the amounts
  shown), each person's avatar, name, facts, amount, include switch, "Por horas" / "Sueldo fijo" and "Se carga a" (D7).
  Payroll period note as drawn.
- **Save:** errors in Spanish as the API sends them, in the sheet; success closes it, refetches the list and shows the
  toast (D10). Gastos' Por pagar refetches when the user goes back.
- **Money** as `Decimal`, amounts sent as JSON numbers with 2 decimals; dates as `StoreDay`, Mexico City clock.

## Steps

Logic in FarmaciaKit, RED → GREEN → REFACTOR (`cd FarmaciaKit && swift test --filter …`). "Today" is injected. Reuses
S21's `RecurringRule`, `UpcomingExpense`, enums and S22's `dueDates` port and Tipo labels.

1. ✅ **Models (FarmaciaKit).** Add `startDate`, `remindDaysBefore`, `remindTime`, `paused` to `RecurringRule`;
   `PayrollConfigRow` (`fixedAmount` as `Decimal?`, `mode` lenient).
   - given the API's rule JSON with `remindDaysBefore: null`, `reminder` should be `.none`
   - given `mode: "SALARY"`, it should decode as `.unknown` without failing the list
2. ✅ **Schedule (FarmaciaKit, D1, D2).** `RecurringSchedule`: fields per freq, `startDate` for a new rule and for a
   schedule edit, the rule line, "Próximo" (short and long), and the overdue warning.
   - given Mensual día 1 on 28 nov, startDate should be 2026-12-01, line "Mensual · día 1", next "martes 1 de diciembre"
   - given Quincenal lunes with Primer pago 7 dic, body `freq: BIWEEKLY, weekday: 1, startDate: 2026-12-07`
   - given Anual Próximo pago 25 mar, body `dayOfMonth: 25, startDate: 2027-03-25`, line "Anual · 25 mar"
   - given an edit from día 1 to día 5 with 1 overdue occurrence, the warning should say "Tiene 1 pago vencido…"
   - given an edit of only the reminder, the body shouldn't have `startDate`
3. ✅ **Rule draft and bodies (FarmaciaKit, D3, D9, D10).** `RecurringDraft` from a template, a rule, or blank; `canSave`;
   POST body; PUT body with changed fields only (`null` to clear); autoPaid off for Varía; payroll locks kind and store.
   - given blank, `canSave` false until Nombre, Tipo and Monto
   - given Luz (CFE) template, body `kind: VARIES, freq: BIMONTHLY, periodRule: BILL_MONTHS`, no `amount`
   - given Sin aviso on an edit, PUT body `remindDaysBefore: null`; given 7 días antes, `7` and `remindTime: "09:00"`
   - given Siempre igual with Se cobra solo, then Varía, `autoPaid` should be false
4. ✅ **List (FarmaciaKit, D4–D6, D8).** `RecurrentesList.make(rules:upcoming:general:role:today:)` → sections, rows, order,
   "≈ al mes".
   - given Agua overdue 20 nov and Renta next 1 dic, Agua should come first with "Próximo: venció 20 nov"
   - given a paused rule, it should be last with "En pausa: no aparece en Por pagar" and no "Próximo"
   - given the payroll occurrence due today with `payroll: []`, "Próximo" should be the next Monday
   - given Renta $8,500 Mensual and Internet $599 Mensual and a Quincenal $1,000, "≈ $11,265.67 al mes"
   - given role encargado, rows shouldn't be editable and the payroll line shouldn't count people
5. ✅ **Payroll config (FarmaciaKit, D7).** Staff rows from team members, config and summaries; the estimate line; PUT
   body with changed people only.
   - given Dolores FIXED $1,000 home Oriente, row "Sueldo fijo por semana · todo se carga a Oriente" $1,000.00
   - given Dolores' home changed to Lolita while editing Oriente's nómina, amount "—" and she leaves the estimate
   - given a person with no config row, she should show included, Por horas
   - given only Nohemi switched off, PUT body `[{teamMemberId: noh, included: false}]`
6. ✅ **API (app).** `recurringRules(locationId|general)`, `createRecurringRule`, `updateRecurringRule`,
   `deleteRecurringRule`, `payrollConfig`, `setPayrollConfig`; reuse `upcoming(days:)`, `teamMembers`, `payrollSummary`.
7. ✅ **View (app).** `RecurrentesView` (pushed from the Gastos pill and the S21 card), `RecurrenteEditorSheet`, the
   payroll section, the delete dialog (D11), offline (D12). Colors and numbers per S0 tokens.
8. **Simulator smoke** (owner, accountant, manager; light and dark; a scratch DB with rules, like S21): create Renta from
   the empty state; edit Luz (estimate read only); Quincenal from a date; Anual; general rule (owner); pause and resume
   (leaves and returns to Por pagar); delete (its paid expense stays in the month); payroll: switch a person off, set a
   fixed salary at Lolita; manager read only; offline. Check against the board source (same `rol` and `estado`) and
   list what couldn't be checked.
9. `graphify update .`, `/tdd-review`, `swiftui-pro`, `swift-concurrency-pro` (the two-call payroll save, refetch after
   save), fix the findings, report in `tasks/ios-handoff.md`.

## As built (steps 1–7)

- **Step 1:** the reminder is `RecurringRule.remindDaysBefore: Int?` (nil = Sin aviso), not a separate `reminder` enum.
  `startDate` is optional (`StoreDay?`) so old fixtures without it still decode. `PayrollConfigRow.mode` reuses
  `PayrollPerson.Mode` (lenient: "SALARY" → `.unknown`, read as hours). The app's own `PayrollConfigEnvelope` (S22) now uses
  FarmaciaKit's.
- **Bug fixed (S22, High):** POST /expenses/recurring reads a missing `locationId` as a general rule (unlike POST /expenses),
  so "Se repite" on a store expense made a general rule. `CreateRecurringRuleRequest` now sends the store id
  (`ExpenseDraft.storeId`); the S22 test that expected no `locationId` now expects the store.
- **Step 2:** "Primer pago" sets the Quincenal weekday (the "Cada" row reads it). A new rule's Cada 2 meses / Anual
  "Próximo pago" defaults to the same day next month (as the board's samples). "Schedule changed" compares the next 3 due
  dates of the edit with the rule's own (from its `startDate`), so an untouched rule never resends `startDate`.
- **Step 3:** PUT bodies are `[String: RecurringBodyValue]` (`.null` clears). An edit with no changes saves nothing and
  closes. Payroll leaving Nómina for another type goes back to Siempre igual; a saved rule's Tipo menu is locked for payroll.
- **Step 4:** a payroll week paid today (`payroll: []`) is skipped for "≈ al mes" too, not only for "Próximo" (else it
  counted $0 instead of next week's amount).
- **Step 5:** initials follow the board ("Maria Dolores Santamaria" → DS). A person with no shifts last week reads
  "última semana sin turnos aún" (the board's copy for a new person). A failed PUT of the rule after the people saved
  shows "Los cambios de las personas ya se guardaron, pero la nómina no: {API message}" and a retry doesn't resend people.
- **Step 7:** payroll's frequency is shown read only ("Semanal"): payroll is always weekly, so the payroll editor has no
  frequency chips (the board draws them). Day of the month is a 1–31 picker (the board cycles sample days).
  "Se carga a" is a menu of the stores the caller can access (`availableLocations`).

- **Review fixes (Medium):** switching to Cada 2 meses or Anual sets "Próximo pago" to the first date on or after today
  on the chosen day of the month, so the picker shows the date that is sent (`RecurringDraft.setFrequency`). A create
  whose answer was lost (timeout, no network) checks the rules first: one that appeared since the first try with the same
  name, kind and store counts as saved (`RecurringDraft.savedMatch`); a new Nómina is re-checked on fresh rules before
  the POST (`payrollConflict`). The team load ignores a cancelled task.

## Decisions after the build (Fredy)

- The general rules S22's "Se repite" made by mistake were test data only: no cleanup.
- "Los cambios de las personas ya se guardaron, pero la nómina no: …" is approved.

## Open items

- Step 8 simulator smoke, owner in Piedra done 2026-12-01 (iPhone 17, local API): the Gastos pill opens the list; a
  general rule sits under "Generales del negocio"; a new store rule (Internet, $599, Mensual) saves with the store's
  `locationId` (the S22 fix) and the toast "Listo: aparecerá en Gastos › Por pagar."; Por pagar refetches on the way
  back ("Vence hoy", no "Del negocio"); switching to Anual keeps the picker and "Próximo" on the same day.
  Still open: accountant and manager, Noche, offline, the payroll section and its two-call save, and the create retry
  after a cut connection. Then step 9 (`/tdd-review`, swiftui-pro, swift-concurrency-pro review, `tasks/ios-handoff.md`).
- Low: the 9:00 reminders themselves are S25; the preview's payroll line uses the "Por persona" estimate (empty until the
  team loads).
- Low: a store with only general rules shows an empty "Activos" header.
- Low: `storeId` falls back to "" when the session has no store.
- Low: create retry, `savedMatch` matches on name, kind and store only. If another device creates the same rule
  between a failed first try and the retry, this sheet closes as saved and its own values are not sent.
- Low: create retry, if the first try's refetch also failed and the user renames the rule before retrying, a second
  rule can be created.
- Low: some tests bundle several behaviors in one `@Test`.
- Low: Cancelar after a half-saved payroll (people saved, rule not) doesn't refetch the list.
- Low: the payroll people list includes members Square assigns to the store plus fixed salaries homed here; someone with
  hours here but no assignment isn't listed (same as S22's people chips).

## Not in this epic

- Scheduling the reminders and the widget (S25), Nómina screen and shift edits (S24), paying occurrences (S21's Por
  pagar), creating a rule from Nuevo gasto (S22 D6).
