# Epic S24: Nómina

**Branch:** `feature/nomina` (from `main` at `a04fe01` or later: it reuses S22's `PayrollWeeks`/`StoreDay` and S23's
`PayrollConfigRow` and initials).
**Plan:** `tasks/canvas-plan.md` § S24.
**Board:** `~/dev/farmacia-design/boards/Nomina.dc.html` (canvas Version 292, farmacia-design `2310e3c`, no edits since;
not synced into `docs/design/` yet, waiting on Fredy). Snapshots: `~/dev/farmacia-design/out/snaps/Nomina/` (piedra,
nieve, noche × dueño, encargado, contador; default state only). States (`estado`): semana, en turno (default),
cargando, sin turnos, sin tarifa, ajustar turno, cambios, eliminar, sin conexión · guardado, sin conexión · nada
guardado, sin conexión · sin equipo. Props: `rol` dueño / encargado / contador; `alcance` Oriente / Todas (dueño only);
`persona` Jaquelín (2 sucursales) / Dolores (sueldo fijo). The board's code comments name stale API details (see B7):
every path below was checked against the ops controllers.
**API:** farmacia-ops main `65ffc63` (2026-12-01; `apps/api/src/labor/` unchanged since `26a8b67`, 2026-11-25):
`labor.controller.ts` / `labor.service.ts` (`GET /labor/team-members`, `GET /labor/active-shifts`,
`GET /labor/payroll-summary`, `PUT|DELETE /labor/shifts/:id`), `auth.guard.ts` (`scopedLocationId`,
`assertLocationAccess`), `GET /expenses/payroll-config` (S23).
**Status:** approved by Fredy (2026-12-01): D1–D11 as proposed. Ops O1–O3 deployed in 469c9df (farmacia-ops main, 2026-12-02; branch `fix/labor-shift-store-access` a5907af, ec4176d); O4 (codes) declined, status mapping stays. Board fixes B1–B14 sent to the design session. Steps 1–8 built on `feature/nomina` (not committed yet); step 9 (simulator smoke) and step 10's reviews open.

Goal: Más › Nómina opens a new screen for the owner, the manager and the accountant. It shows who is clocked in now, a
person's shifts from Square for a week, a month or a range, what those shifts cost and which store pays for them, and
for owner and manager a sheet to fix a shift's entrada or salida or delete a shift clocked in by mistake. Paying payroll
stays in Gastos › Por pagar (S21) and Nuevo gasto (S22); who is paid by hours or a fixed salary stays in Recurrentes ›
Nómina (S23). This screen only reads and corrects the hours those screens pay from. Every word, number and request body
comes from FarmaciaKit; the view model only does the network calls.

## Who sees what

| | Dueño | Encargado | Contador |
|---|---|---|---|
| Open Nómina from Más | ✓ | ✓ | ✓ (Más already gates it with `canManageExpenses`) |
| Scope | "Oriente" / "Todas" switch (every store) | session store, subtitle "· tu sucursal" | session store |
| People chips | the store's team (D1); everyone in "Todas" | the store's team (D1) | the store's team (D1) |
| "En turno ahora" | ✓ store or all (D9) | ✓ session store | ✓ session store |
| Shifts, totals, store split | ✓ split in "Todas" | ✓ this store's shifts only | ✓ this store's shifts only |
| "También trabajó en {otra}" note | ✓ (D2) | ✗ (API scopes them to their store; B1) | ✗ (same, until ops #19) |
| Fixed-salary and "no entra en nómina" notes | ✓ | ✗ (payroll-config is owner, accountant; D5) | ✓ |
| Ajustar / eliminar turno | ✓ shifts at any of our stores | ✓ shifts at the session store (D6) | ✗ footer "Solo el dueño o el encargado ajustan turnos." (API: PUT/DELETE are owner, manager; 403 otherwise) |

Cashier never reaches it (Más hides Nómina). Tab bar as drawn: five tabs for dueño and encargado, four for contador
(pushed screen, tab bar visible; the sheet hides it).

## What the API does (checked on farmacia-ops main 65ffc63)

- **`GET /labor/team-members`** (owner, manager, accountant): `{ success, count, data }`, every ACTIVE, non-owner
  Square team member: `id, givenName, familyName, fullName, status, locations[{locationId, locationName}]` (our open
  stores Square assigns them to; `ALL_CURRENT_AND_FUTURE_LOCATIONS` → every open store). **No store scoping on main:** a
  manager gets every member of the business. Branch `fix/team-members-manager-scope` (79abd75, 9d52be4) trims it to the
  manager's stores; it is reviewed and approved but **not merged**, waiting on Fredy with the 2026-11-26 batch (#14,
  #15, #16–18, #19/C5, #20, #22–24). Nothing from that batch is on main (no #20 per-store role 403, no #22
  rate/otherStores). Square down → 502 "Failed to fetch team members from Square".
- **`GET /labor/active-shifts?locationId`** (owner, manager, accountant): `{ success, data: [{teamMemberId, name (null
  when Square has none), locationId (ours), startAt (RFC3339)}] }`, open timecards at our stores (one page of 200).
  Scope (`scopedLocationId`): the owner gets every store unless naming one; anyone else gets their session store when
  they leave it out, or may name any store in their `accessibleLocations` (any role there, so a manager who is a
  cashier at the other store can read it: #20, not on main). Unknown store → 404 "No se encontró la sucursal …";
  no access → 403 "No tienes acceso a esta sucursal"; Square down → 502 (English).
- **`GET /labor/payroll-summary?teamMemberId&startDate&endDate|weekOffset&locationId`** (owner, manager, accountant):
  **one person per call.** Period: `startDate`+`endDate` (YYYY-MM-DD, both or neither: 400 "Elige la fecha de inicio y
  la de fin para un rango personalizado"; start > end: 400 "La fecha de inicio debe ser anterior o igual a la de fin")
  or `weekOffset` (0 = this week, Monday to Sunday, Mexico City). Same store scope as active-shifts (owner without
  `locationId` = every store). Response: `teamMemberId, period{startDate,endDate}, hourlyRate (number, most recent rate
  in the period, 0 when Square has none), currency ("USD" by default: ignore it), totalWorkedMinutes, totalHours,
  totalMinutes, workedDays, totalCost, stores[{locationId|null, locationName|null, workedMinutes, cost}],
  shifts[{shiftId, date (store day), startAt, endAt|null, status, workedMinutes, hours, minutes, hourlyRate, currency,
  cost, jobTitle, locationId|null, locationName|null}]`. Each shift's `cost` = minutes/60 × its rate, rounded to the
  cent; **a store's `cost` is the sum of its shifts in cents and `totalCost` the sum of the stores** (so the API already
  adds up; the board comment saying it rounds once from minutes is stale, B7). An open shift counts to the server's
  now at request time. `workedMinutes` is start to end: breaks are not taken out. Missing `teamMemberId` → 400 (English).
  Square down → 502 "Failed to fetch timecards from Square" (English).
- **`PUT /labor/shifts/:id`** (owner, manager; accountant 403) body `{startAt?, endAt?: string|null}`, RFC3339 with
  offset ("2026-08-10T09:00:00-06:00"). Neither field → 400 "Indica la hora de entrada, la de salida o ambas". The
  server reads the timecard, spreads it with the new times and the version it just read, and writes it to Square.
  `endAt: null` clears the salida (status not touched). **No check of the timecard's store against the caller** (a
  manager can change any store's shift by id: O1), **no check that salida > entrada or that times aren't in the
  future** (Square's refusal comes back as 502 "Failed to update shift in Square", English: O2). Unknown id → 404 "No se
  encontró el turno {id} en Square". Response `{ success, message: "Shift updated", data: ShiftSummary }` **without
  `locationId`/`locationName`** (O3).
- **`DELETE /labor/shifts/:id`** (owner, manager): deletes the timecard in Square. Same missing store check (O1).
  404 as above; Square down → 502 "Failed to delete shift in Square".
- **Since 469c9df (deployed 2026-12-02, ops O1–O3):** `PUT`/`DELETE /labor/shifts/:id` read the shift from Square
  first and check access to its store: 403 "No tienes acceso a esta sucursal" (owner always passes), 404 "No se encontró
  el turno <id> en Square". `PUT` 400s in Spanish, checked before Square: "La salida debe ser después de la entrada",
  "No puedes registrar horas futuras" (1 minute of slack), "Un turno cerrado necesita hora de salida" (`endAt: null` on a
  closed shift is refused, accepted on an open one), "Hora no válida: usa fecha y hora con zona…". Square's refusals and
  read failures are Spanish 502s: "Square no aceptó el cambio del turno; no se cambió nada" (PUT), "Square no borró el
  turno; inténtalo de nuevo" (DELETE), "No pudimos leer el turno en Square; inténtalo de nuevo" (both). The PUT answer
  adds `locationId`/`locationName`. Still no `code` (O4 declined). Also live: POST/PUT `/expenses/recurring` 409
  `PAYROLL_RULE_EXISTS` (S23).
- **No labor error carries a `code`.** Spanish messages: the 400s above, 403, 404. English: 502s and "teamMemberId is
  required" (O4).
- **`GET /expenses/payroll-config`** (owner, accountant; S23): `mode HOURS|FIXED`, `fixedAmount` (one week), `included`,
  `homeLocationId`, one row per person for every store. A manager can't read it.
- **Offline:** `OfflineReplay` replays only POSTs on its replay-safe list (receive, adjustments, `/expenses`,
  `/products`), each deduped by `clientRequestId`. `PUT`/`DELETE /labor/shifts/:id` carry no request id and aren't on the
  list, so shift edits are never queued (D10).
- Not S24, for the record: POST/PUT `/expenses/recurring` will answer 409 `PAYROLL_RULE_EXISTS` once deployed (S23's
  `payrollConflict` re-check already covers it).

## Existing code: what stays, what moves, what is new

- **Replaced:** `FarmaciaApp/Features/Expenses/Views/PayrollView.swift` (one person, a Día/Semana/Mes/Rango picker, a
  shift editor that edits entrada and salida, delete with an alert, `PayrollDateFormatting` in device time). MoreView's
  `NavigationLink { PayrollView() }` points to the new `NominaView` instead; same label "Nómina".
- **Shrinks:** `PayrollViewModel.swift`. `ExpenseFormView` (editing an old expense) still uses its `loadTeamMembers` /
  `selectMember` / `summary.expenseDetails` to fill payroll notes, so those stay until that form is redone. Its shift
  code goes: `updateShiftTimes` (ISO8601DateFormatter in GMT, a `Double` re-total that drops the store split) and
  `deleteShift` (same `Double` re-total) are replaced by D7/D8's refetch.
- **Stays as is:** `PaySheet.swift` (S21: pays a Por pagar occurrence, payroll included; opened from `GastosView`, not
  from Nómina). `PayrollEntry`, `PayrollSummaryInput`, `PayrollConfigInput`, `PayToast`/`PayError`,
  `GastoNuevoSupport` (S22 Nuevo gasto's payroll), `PayrollStaff` (S23 Recurrentes' "Por persona"): none of them is
  about shifts. S24 reuses `PayrollStaff.initials`, `PayrollWeeks` (Monday–Sunday), `StoreDay`, `TeamMemberRecord`
  (`works(at:)`), `PayrollConfigRow`.
- **Moves into FarmaciaKit:** the app's `Models/Payroll.swift` shift fields (`ShiftSummary`, Double money,
  device-time parsing) become `PayrollSummaryRecord.Shift` (Decimal cents, store clock); `TeamMember` callers move to
  `TeamMemberRecord`. `Payroll.swift` keeps only what `ExpenseFormView` still decodes.
- **New in FarmaciaKit:** `ActiveShiftRecord`, `NominaPeriod`, `NominaTeam`, `NominaSummary`, `ShiftEdit`, `EnTurno`,
  `NominaError` (steps below). **New in the app:** `NominaView`, `ShiftSheet`, `NominaViewModel`, endpoint
  `laborActiveShifts` (register the new files in `project.pbxproj`).

## Decisions (approved by Fredy 2026-12-01, all as proposed)

- **D1. Who the chips list (team-members isn't scoped on main).** On main a manager gets the whole business's team; the
  unmerged branch trims it to their stores. *Proposal:* the app filters either way: in a store scope (manager,
  accountant, owner's "Oriente") the chips are members whose `locations[]` include the session store, plus anyone in
  "En turno ahora" at that store who isn't assigned (so a live person always has a chip). Owner's "Todas": every member.
  Order: people en turno first, then by name. The filter becomes a no-op once the branch merges; nothing to change then.
  Short name and initials as the board: "Maria Dolores Santamaria" → "Dolores", "DS" (reuse `PayrollStaff.initials`'
  "Maria" rule for the short name too). A person with hours here but no assignment and not live isn't listed (same Low
  as S23). *Alternative:* wait for the branch and show the API list as is (a manager would see the other store's staff
  until it merges).
- **D2. One summary call per person, and the other store.** The board's dueño in "Oriente" sees "Jaquelín también
  trabajó en Farmacia Lolita: 1 turno, 6:58 h ($174.17). Eso se carga a Farmacia Lolita; velo en «Todas»." and the
  encargado sees the same note. The API gives a manager and an accountant **only the session store's shifts** (and
  naming the other store is #20's hole, not a feature). *Proposal:* owner: one `payroll-summary` call without
  `locationId` for both scopes; "Oriente" shows the session store's shifts and the note from the rest, "Todas" shows
  everything with the split. Manager and accountant: send `locationId` = session store explicitly (never rely on the
  default, never name another store); no "también trabajó" note (B1). Shifts with `locationId: null` (a Square location
  that isn't ours) show only in "Todas" as "otra ubicación de Square" (`PayrollSummaryRecord.unknownStoreName`), not
  editable.
- **D3. Periods.** The board has Semana / Mes / Rango (the old screen also had Día). *Proposal:* Semana / Mes / Rango,
  no Día. The screen opens on this week (the board's default state "en turno"), and a tap in "En turno ahora" jumps to
  this week. Semana: Monday–Sunday in the store's clock (`PayrollWeeks`), label "23 – 29 nov 2026", sub "Esta semana ·
  lunes a domingo" / "Semana pasada" / "Hace {n} semanas" (not "Semana pasada · se paga hoy": the pay day is the payroll
  rule's weekday, which this screen doesn't load; B4). Mes: the 1st to the last day, label "Noviembre 2026", sub "Este
  mes · al lunes 23" for the current month. Rango: a sheet with two dates, start ≤ end ≤ today. "Periodo siguiente" is
  disabled on the current period. Every request sends `startDate`/`endDate` from `StoreDay` (never `weekOffset`), so the
  label and the request come from one Kit type. Switching grain to Semana goes to this week (the board jumps to last
  week; either is fine).
- **D4. Totals are the rows shown.** *Proposal:* each shift's `cost` decoded to exact cents; the card total = sum of the
  shown shifts (in a store scope, only that store's), the split in "Todas" = each store's shifts, the total = the sum of
  the split; facts "{n} días · {h:mm} h · $25.00 por hora · solo en Oriente" (or "· las dos sucursales"/"· las {n}
  sucursales" from data, B5). Caption "Se carga a Oriente" / "Total a pagar · las dos sucursales". An open shift adds
  "y sigue sumando" and the footer line "El turno abierto cuenta hasta ahora; el total cambia hasta que marque salida.";
  numbers are as of the fetch (no ticking). Rate 0 with shifts → the board's "sin tarifa" note "{Nombre} no tiene tarifa
  por hora en Square, así que todo sale en $0. Ponla en Square › Personal › {Nombre} › Pago." `Decimal` throughout.
- **D5. Fixed salary and people out of payroll.** The board's Dolores: "Sueldo de la semana $1,000.00", rows' cost "—",
  note "Dolores tiene sueldo fijo de $1,000.00 por semana (Recurrentes › Nómina). Sus turnos se ven aquí, pero no cambian
  el pago. Se carga a Oriente, su sucursal." Only owner and accountant can read payroll-config. *Proposal:* owner and
  accountant load `GET /expenses/payroll-config` once; FIXED and included → as drawn in Semana (total = `fixedAmount`,
  "Se carga a {home}"); in Mes and Rango the total is "—" with hours only and the same note (a month isn't a whole
  number of weeks; no proration). `included: false` → note "{Nombre} no entra en la nómina (Recurrentes › Nómina). Sus
  turnos se ven aquí, pero no se pagan por nómina." and the total as hours × rate. Manager: no config, so a fixed person
  shows Square's hours × rate like everyone else (B10). In the edit sheet the "Pago del día" diff line is left out for a
  fixed person and for rate 0. *Alternative:* ops ask O5 (`mode` in payroll-summary for the manager).
- **D6. Which shifts can be edited.** The API checks the role but not the shift's store (O1). *Proposal:* the Kit
  decides per row: owner → any shift at one of our stores (`locationId != nil`); manager → only shifts whose
  `locationId` is the session store (their summary only has those anyway); accountant → none; offline → none (footer
  "Sin conexión: los turnos no se pueden ajustar."). Editable rows show a chevron and "…, ajustar" in VoiceOver; others
  aren't buttons. This holds until O1 ships and stays after it.
- **D7. The edit sheet ("Ajustar turno").** The board edits only the salida (its sample bumps it 9 minutes), draws
  Entrada as a plain field while the footer says "Toca un turno para corregir la entrada o la salida", and has a "Marcó
  salida" switch on every shift ("Apágalo si sigue trabajando"). Turning it off on a closed shift sends `endAt: null`,
  which leaves the Square status CLOSED with no end (untested in ops). *Proposal:*
  - Entrada and Salida are both time pickers, store clock (America/Mexico_City), the shift's day fixed (moving a shift to
    another day is delete + clock in again). A salida earlier than the entrada is the next day ("+1 día" after the time).
  - The "Marcó salida" switch shows **only on an open shift**: on = add the salida (default now, to the minute), hint
    "Apágalo si sigue trabajando"; off = "Sigue en turno: el tiempo cuenta hasta ahora". A closed shift can't be
    reopened (B3; ask O2 if Fredy wants it).
  - Kit checks before Guardar (Spanish, in the sheet): salida after entrada ("La salida debe ser después de la
    entrada.", only when they're equal, since an earlier salida is the next day), no time in the future ("No puede ser
    después de ahora."). Square's own refusals arrive as 502 (D11).
  - "Vas a cambiar" lists Entrada / Salida ("8:00 a.m. → 3:00 p.m.", "sin salida → 4:51 p.m."), Duración and "Pago del
    día" (minutes × the shift's rate, cents rounded half up like the server; left out per D5). No change → button "Sin
    cambios", disabled; else "Guardar cambios". "El cambio se guarda en Square." under it.
  - Body: only the changed fields, times as RFC3339 with the store's offset ("2026-11-16T08:00:00-06:00"), seconds 00.
  - After a 200: close, toast "Turno del lunes 16 de noviembre guardado en Square", refetch the summary and active
    shifts (the PUT answer has no store, O3; the refetch also keeps D4's sums from the server's rows). No local patch.
  - For a shift in a week before this one, a line above Guardar: "Si esta semana ya se pagó, el cambio no corrige el
    gasto: ajústalo en Gastos." (the API doesn't say whether it was paid; B8).
- **D8. Delete.** *Proposal:* as drawn: "Eliminar turno" (red) → inline card "¿Eliminar el turno del lunes 16 de
  noviembre?" / "Se borra de Square y deja de contar en la nómina (6:48 · $170.00). Úsalo solo si marcó entrada por
  error. No se puede deshacer." / "No" / "Eliminar". Allowed on open shifts too (the accidental clock-in case); "(6:48 ·
  $170.00)" drops the money per D5. After a 200: close, toast "Turno del lunes 16 de noviembre eliminado", refetch both.
  A 404 (already gone) refetches too and shows the API's message.
- **D9. "En turno ahora".** *Proposal:* `GET /labor/active-shifts` with `locationId` = session store (owner's "Todas":
  none). One row per open shift: full name (null → "Sin nombre en Square"), "en {sucursal} · desde 8:00 a.m.", duration
  from `startAt` to the fetch time ("7:42 h"), caption "act. 3:42 p.m.". The green dot on that person's chip. Tap → that
  person, Semana, this week. Hidden when empty. Loaded with the team, again on pull to refresh and after a save or
  delete; no timer. Offline: the card hides and the line "Sin conexión: no se sabe quién está en turno ahora." shows.
- **D10. Offline and what's kept.** The board draws "Sin conexión · lo guardado" ("Guardado hoy a las 9:15 a.m. Pudo
  cambiar en Square desde entonces. Para ajustar turnos necesitas conexión." + Reintentar), "nada guardado" (with "Ver
  lo guardado: 9 – 15 nov") and "sin equipo" ("…este teléfono aún no tiene nada guardado…"), which implies a cache.
  S23 chose no cache. *Proposal:* a memory-only cache for the session: the team, payroll-config and each
  person+period summary fetched, with its time; cleared on lock, logout and store switch. Wages never go to disk.
  Offline with a cached summary → banner as drawn; without → the "nada guardado" card, and "Ver lo guardado: {periodo}"
  goes to that person's most recent cached period; no team cached → "sin equipo" with copy "Los empleados y sus turnos
  vienen de Square y aún no se han cargado. Conéctate a internet y vuelve a intentar." (B12). No queued edits (D7/D8 need
  the network; OfflineReplay doesn't allow them). *Alternative:* a disk cache (survives relaunch; wages on the phone,
  wiped on deactivation), or no cache at all (only "sin equipo" / error + Reintentar, like S23).
- **D11. Errors.** Labor errors have no `code`. *Proposal:* `NominaError.text(_ NetworkError)` maps by status, never by
  message text: 400, 403, 404 → the API's message (Spanish on these routes); 502/5xx → "Square no respondió. Intenta de
  nuevo en un momento."; offline/timeout → `NetworkError`'s own text. Load errors (online) get an error card "No se pudo cargar de Square" + the text + Reintentar
  (the board has none, B14). Sheet errors show inside the sheet and keep it open.

**Ops asks:** O1 (High, security), O2 (Medium); O3–O5 Low, optional. The team-members branch is already approved and
waiting on Fredy (D1 works with or without it).

## Ops asks (to post to farmacia-ops after Fredy's OK)

- **O1 (High, security). Store check on shift edits.** `PUT` and `DELETE /labor/shifts/:id` check only the role at
  the current store. A manager (or, before #20, anyone who is a manager at one store) can change or delete a timecard at
  any store by id. Ask: retrieve the timecard, map its Square location to our store, `assertLocationAccess` with the
  role at that store, 403 "No tienes acceso a esta sucursal" (with a `code`).
- **O2 (Medium). Validate shift times.** Salida ≤ entrada, times in the future and Square's 4xx come back as 502
  "Failed to update shift in Square". Ask: 400s in Spanish with stable codes (e.g. `SHIFT_END_BEFORE_START`,
  `SHIFT_IN_FUTURE`), Square's 4xx passed as 400 with its reason. And say what `endAt: null` on a CLOSED timecard does
  (reopen with status OPEN, or refuse); until then the app doesn't offer it (D7).
- **O3 (Low).** `PUT /labor/shifts/:id` answers without `locationId`/`locationName` (`toShiftSummary` gets no store).
  The app refetches, so only for other clients.
- **O4 (Low).** Labor errors have no `code`, and the 502s and "teamMemberId is required" are in English.
- **O5 (Low, only if Fredy picks D5's alternative).** A manager can't tell a fixed salary from hours: `mode` (not the
  amount) per person in `payroll-summary`.
- **Low, for the record:** the PUT writes with the version it just read, so two people editing the same shift: the
  last one wins silently.

## Board fixes (ask the design session)

- **B1.** D2: the "también trabajó en Farmacia Lolita" note only for the dueño; the API gives encargado and contador only
  their store's shifts.
- **B2.** D7: Entrada tappable like Salida (the footer already promises it); "+1 día" on a next-day salida.
- **B3.** D7: the "Marcó salida" switch only on an open shift; a closed shift's Salida row has no switch.
- **B4.** D3: "Semana pasada" without "· se paga hoy".
- **B5.** D4: "las dos sucursales" from data ("las {n} sucursales").
- **B6.** One date format in the sheet and toasts: "martes 17 de noviembre" (the board has "martes 17" for every day
  but Monday).
- **B7.** Stale comments: "the API rounds the total once, from minutes" (it sums cents per store since 8f78719);
  `payroll-summary?teamMemberId&weekOffset` (the app sends `startDate`/`endDate`); "Cached on the phone" (D10).
- **B8.** D7: the "Si esta semana ya se pagó…" line in the sheet for a past week.
- **B9.** D5: Dolores in Mes/Rango (total "—", hours only, the note); "Pago del día" left out for her.
- **B10.** D5: the encargado's view of a fixed-salary person (no note, hours × rate).
- **B11.** D5: the "no entra en la nómina" note.
- **B12.** D10: "sin equipo" copy for a memory cache (no "este teléfono … guardado"), if Fredy picks it.
- **B13.** Store names as the data has them ("Farmacia Lolita"), not shortened to "Lolita" in rows and "En turno".
- **B14.** D11: an error state (Square didn't answer, online) with Reintentar.

## Rules from the board (no decision needed)

- **Nav:** back to Más, large title "Nómina", subtitle "Turnos marcados en Square en {sucursal}" (+ " · tu sucursal"
  for encargado and contador; "· las dos sucursales" for Todas). Dueño: segmented "{sucursal}" / "Todas".
- **Chips:** horizontal scroll, avatar initials, short name, green dot when en turno; selected = ink fill.
- **Shift rows:** day ("LUN" / "16"), "8:00 a.m. – 2:48 p.m." (open: "8:00 a.m. – en turno"), sub "{sucursal} ·
  Marcado en Square" (open: "En turno ahora · cuenta hasta que marque salida", green), duration "6:48" and cost
  "$170.00" (monospaced; "—" for a fixed salary), chevron when editable. Section "TURNOS" with the count. Footer per
  role/state: "Toca un turno para corregir la entrada o la salida." / "Solo el dueño o el encargado ajustan turnos." /
  "Sin conexión: los turnos no se pueden ajustar.". The board's "Ajustado" sub needs a flag the API doesn't have: always
  "Marcado en Square".
- **Sin turnos:** "Sin turnos en este periodo" / "{Nombre} no marcó entrada en Square entre el 9 y el 15 nov. Si
  trabajó, que marque en Square: desde aquí solo se ajustan turnos que ya existen."
- **Cargando:** skeleton card + rows, "Cargando los turnos de Square…".
- **Sheet:** large detent, no tab bar, "Cancelar" · "Ajustar turno", who line "{nombre completo} · {fecha larga} ·
  {sucursal}", "Entrada"/"Marcó salida"/"Salida", "Vas a cambiar" or "Duración · pago", the button, "El cambio se
  guarda en Square.", "Eliminar turno".
- **Times** "8:00 a.m." / "3:42 p.m." (12 h, es-MX), durations "h:mm", money "$1,049.60", all in the store's clock and
  `Decimal`; dates `StoreDay`, never device time zone.

## Steps

Logic in FarmaciaKit, RED → GREEN → REFACTOR (`cd FarmaciaKit && swift test --filter …`). "Now" and "today" are
injected. Fixtures: Oriente and Farmacia Lolita, Jaquelín ($25.00/h, 6 shifts 16–21 nov, Saturday at Lolita),
Dolores (FIXED $1,000 home Oriente), Karla (no shifts), now = lunes 23 nov 2026 3:42 p.m.

1. ✅ **Models (FarmaciaKit).** `PayrollSummaryRecord.shifts: [Shift]` (`id`, `day: StoreDay`, `startAt: Date`, `endAt:
   Date?`, `isOpen`, `workedMinutes`, `hourlyRate`/`cost` as cents `Decimal`, `locationId?`, `locationName?`);
   `ActiveShiftRecord`. Old fixtures without `shifts` still decode.
   - given a shift with `cost: 192.5`, `cost` should be 192.50
   - given `endAt: null`, the shift should be open
   - given `startAt: "2026-11-16T08:00:00-06:00"`, the store-clock time should read "8:00 a.m." on any device time zone
   - given an active shift with `name: null`, it should decode and display "Sin nombre en Square"
2. ✅ **Periods (FarmaciaKit, D3).** `NominaPeriod` (grain, offset or range) → `startDate`/`endDate`, label, sub,
   `canGoNext`.
   - given Semana offset 0 on lunes 23 nov, params 2026-11-23…2026-11-29, "23 – 29 nov 2026", "Esta semana · lunes a
     domingo", `canGoNext` false
   - given offset 1, "16 – 22 nov 2026", "Semana pasada"
   - given Mes on 23 nov, 2026-11-01…2026-11-30, "Noviembre 2026", "Este mes · al lunes 23"
   - given Rango 1 – 15 nov, label "1 – 15 nov 2026"; given end after today, it should be refused
   - given a week across years (28 dic – 3 ene), "28 dic 2026 – 3 ene 2027"
3. ✅ **Team (FarmaciaKit, D1, D9).** `NominaTeam.make(members:active:role:scope:storeId:)` → chips (short name,
   initials, live) and the "En turno" rows.
   - given a manager at Oriente and 5 members (one only at Lolita), 4 chips
   - given Karla live at Oriente but assigned only to Lolita, she should get a chip
   - given owner "Todas", every member
   - given Maribel live since 2:55 p.m. and fetched at 3:42 p.m., row "en Oriente · desde 2:55 p.m." "0:47 h", caption
     "act. 3:42 p.m."; live people first in the chips
   - given "Maria Dolores Santamaria", "Dolores" and "DS"
4. ✅ **Summary (FarmaciaKit, D2, D4, D5, D6).** `NominaSummary.make(record:config:role:scope:storeId:offline:)` → rows,
   caption, total, facts, split, notes, footer, per-row `canEdit`.
   - given Jaquelín's week 16 – 22 nov in "Oriente" (owner), 5 rows ($170.00, $176.67, $175.42, $177.92, $175.42),
     total $875.43, facts "5 días · 35:01 h · $25.00 por hora · solo en Oriente", and the note "Jaquelín también trabajó en Farmacia Lolita: 1 turno, 6:58 h ($174.17). Eso se carga a Farmacia
     Lolita; velo en «Todas»."
   - given the same as manager, no "también trabajó" note
   - given "Todas", split "Oriente · 35:01 h $875.43", "Farmacia Lolita · 6:58 h $174.17", total = their sum
   - given 3 shifts of 20 min at $25.00 ($8.33 each), the total should be $24.99 (the rows), not $25.00 (1 h × rate)
   - given Dolores FIXED $1,000 in Semana, "Sueldo de la semana" $1,000.00, rows "—"; in Mes, total "—" and the note
   - given Dolores and role manager (no config), hours × rate, no note
   - given `hourlyRate` 0 with shifts, the "sin tarifa" note
   - given an open shift, "y sigue sumando" and the open-shift footer
   - given manager and a Lolita shift, `canEdit` false; given accountant, every row false and footer "Solo el dueño o
     el encargado ajustan turnos."; given offline, false and "Sin conexión: los turnos no se pueden ajustar."
   - given `locationId: null`, the row "otra ubicación de Square", not editable
5. ✅ **Shift edit (FarmaciaKit, D7, D8).** `ShiftEdit` from a shift + now: entrada/salida, switch (open shifts only),
   validation, diff lines, `canSave`, PUT body, delete text, toasts.
   - given a closed shift 8:00–2:48 and salida moved to 2:57, diff "Salida 2:48 p.m. → 2:57 p.m.", "Duración 6:48 →
     6:57", "Pago del día $170.00 → $173.75"; body only `endAt: "2026-11-16T14:57:00-06:00"`
   - given no change, `canSave` false and label "Sin cambios"
   - given an open shift and the switch on, salida = now to the minute; body `endAt` only
   - given a closed shift, no switch (`endAt: null` never sent)
   - given entrada 10:00 p.m. and salida 6:00 a.m., salida is the next day ("+1 día"), duration 8:00
   - given salida = entrada, "La salida debe ser después de la entrada."; given salida after now, "No puede ser
     después de ahora."
   - given a fixed-salary person, no "Pago del día" line
   - given a shift in last week, the "Si esta semana ya se pagó…" line; this week, none
   - given delete of 16 nov, "¿Eliminar el turno del lunes 16 de noviembre?" and "(6:48 · $170.00)"; toasts as D7/D8
6. ✅ **Errors and cache (FarmaciaKit, D10, D11).** `NominaError.text(_:)` by status; `NominaCache` key rules and "Ver lo
   guardado" pick.
   - given a 502 with "Failed to update shift in Square", "Square no respondió. Intenta de nuevo en un momento."
   - given a 404 "No se encontró el turno x en Square" or a 403 "No tienes acceso a esta sucursal", that message
   - given Jaquelín cached for 9 – 15 nov and 16 – 22 nov and asked for 23 – 29 nov offline, "Ver lo guardado: 16 – 22
     nov"; given a store switch, the cache should be empty
7. ✅ **API (app).** `laborActiveShifts` (`/labor/active-shifts?locationId`); `payroll-summary` with
   `startDate`/`endDate` and `locationId` per D2; reuse `laborTeamMembers`, `laborUpdateShift`, `laborDeleteShift`,
   `payrollConfig`. Decode with FarmaciaKit's records.
8. ✅ **View (app).** `NominaView` (pushed from Más), the scope switch, chips, "En turno ahora", period bar and Rango sheet,
   totals card, shift list, `ShiftSheet` (D7, D8), offline banner and cards (D10), error card (D11), toasts.
   `NominaViewModel` (`@Observable`, one load task cancelled on chip/period/scope change so a late answer can't
   overwrite a newer one). Drop `PayrollView.swift` and `PayrollViewModel`'s shift code; MoreView links `NominaView`.
   Colors and numbers per S0 tokens.
9. **Simulator smoke** (owner, manager, accountant; light and dark; local API with Square sandbox shifts): this week
   with an open shift ("y sigue sumando", En turno card, tap → week); last week; Mes; Rango; owner "Todas" split and
   the "también trabajó" note; Dolores fixed (owner) vs manager view; add a salida to an open shift; move a salida
   (Pago del día diff, toast, refetched total); next-day salida; delete with confirm; accountant read only; manager
   can't edit a Lolita shift; offline with and without a cached period; Square down (502 card). Check against the
   board source (same `rol`, `estado`, `persona`) and list what couldn't be checked (Square sandbox may refuse some
   timecard edits: note which).
10. `graphify update .` (`--force`: PayrollView is deleted), `/tdd-review`, `swiftui-pro`, `swift-concurrency-pro`
    (load cancellation, refetch after save), fix the findings, report in `tasks/ios-handoff.md`.

## As built (steps 1–8)

- **Step 1:** `PayrollSummaryRecord.Shift` is decoded leniently (a shift without a readable start is dropped, not the
  summary), so old fixtures still decode. Times go through `StoreClock` (Mexico City): `time` ("8:00 a.m."), `rfc3339`
  ("…-06:00", seconds 00), `date` (RFC3339 with or without fractional seconds). The PUT answer decodes into the same
  `Shift` through `ShiftEnvelope`, with `locationId` optional (today's API has none; ops O3 adds it).
- **Step 2:** `NominaPeriod` is an enum (`week(offset:)`, `month(offset:)`, `custom`). A past month's sub reads "Mes
  completo" (the epic only had the current month's). `isBeforeThisWeek` drives the D7 paid-week line.
- **Step 3:** chips are ordered en turno first, then by short name. A live person with no name shows "Sin nombre en
  Square". `NominaScope.make(role:storeId:wantsAll:)` gives managers and accountants the session store whatever is asked.
- **Step 4:** `NominaSummary.paysByHour` (not a fixed salary, Square has a rate) decides the sheet's "Pago del día" and
  the delete text's money. A fixed salary's caption in Mes/Rango reads "Sueldo fijo" with total "—". Rows show "(+1 día)"
  on a salida the next day.
- **Step 5:** entrada and salida are kept as store-clock minutes on the shift's day; a salida earlier than the entrada is
  the next day, an equal one is the error "La salida debe ser después de la entrada.". A salida or entrada after now is
  "No puede ser después de ahora.". No 24-hour cap (with the day fixed, a shift can't pass 24 h).
- **Step 6 (departure, D11):** a 403 reads "No tienes acceso a esta sucursal." from the status, because the app's
  `NetworkError.from` drops a 403's body (`.unauthorized`). A 5xx loses its status in `.serverError`: on a shift save or
  delete the API's own message is shown (Spanish since 469c9df: "Square no aceptó el cambio del turno; no se cambió
  nada", "Square no borró el turno; inténtalo de nuevo", "No pudimos leer el turno en Square; inténtalo de nuevo"), with
  our line only when it's empty; loads (still English 502s) always get "Square no respondió. Intenta de nuevo en un
  momento.". 400 and 404 show the API's message, which is how ops O2's 400s reach the sheet. Nothing branches on the text.
- **Step 6 (cache):** `NominaCache` keys the session on employee + store + PIN-login time (`AuthManager.sessionStartedAt`,
  new; a refresh keeps it), so another employee, a store switch or a new PIN login empties it. Memory only.
- **Step 7:** `APIClient.activeShifts`, `updateShift`, `deleteShift`; endpoint `laborActiveShifts`. **Departure (D9):**
  the owner asks active-shifts for every store once and the scope filters on the phone, so "Oriente"/"Todas" needs no
  call; managers and accountants send the session store. Owner payroll-summary: no `locationId` (D2); others: the
  session store.
- **Step 8:** `NominaView` (chips, En turno, period bar, totals, shifts, offline cards, Rango sheet, `ShiftSheet`) and
  `NominaViewModel` (`@Observable`; one summary task cancelled on every change; refetch summary and active shifts after a
  save or delete, and after a 404). Pickers run in the store's time zone (`.environment(\.timeZone, StoreClock.timeZone)`).
  Non-editable rows aren't buttons. `PayrollView.swift` is deleted; MoreView and S21's `PaySheet` "Revisar turnos" open
  `NominaView`. `PayrollViewModel` keeps only what `ExpenseFormView` uses; `Models/Payroll.swift` lost
  `UpdateShiftTimesRequest`/`ShiftUpdateResponse`.
- **Works on both APIs:** before 469c9df (no store check, English 502s, PUT answer without store) and after (403 store
  check, Spanish 400/502, store in the PUT answer): the app checks the shift's store itself (D6), maps by status and
  refetches after a change instead of reading the PUT answer.

- **Review fixes (reviewer, 2026-12-02):**
  - **H1:** a closed shift longer than a day lost a day: the sheet rebuilt the salida's day from "earlier than the
    entrada = next day", so an untouched 25 h shift read as changed ("Duración 25:00 → 1:00") and moving only the entrada
    sent a salida 24 h early. `ShiftEdit` now keeps the salida's day offset from the shift until the salida is picked
    (then the rule applies; the "Marcó salida" switch uses now's day), and the check is "salida ≤ entrada" on the full
    dates, so an untouched exactly-24 h shift has no error. Rows and the sheet say "(+1 día)" / "(+2 días)".
  - **L1:** `AuthManager.clearSession` also empties `NominaSessionCache`.
  - **L2:** `loadTeam` and `loadActive` return on a cancelled task (`NominaError.isCancelled`: `CancellationError` or
    `NetworkError.cancelled`), so a store switch doesn't flash the error card. **L3:** `configure` cancels the summary
    task.
  - **L5:** the Rango sheet hangs off the period bar, not next to the shift sheet on the ScrollView. **L6:** Cancelar is
    disabled while saving.

- **Board sync (canvas 59de776, design review), 2026-12-02:**
  - **L7 (review), revised after 16b0e40** (replaced 2027-01-01, see "Forgotten shifts"): on a closed shift a picked salida goes on the day closest to the shift's
    original salida, among the days where it isn't before the entrada. A 25 h shift with 9:30 p.m. picked is 25:30 h, a
    73 h shift keeps its 3 days, scrolling the picker away and back leaves it unchanged, and an ordinary overnight shift
    (10 p.m. – 6 a.m.) corrected to 11:30 p.m. ends the same day (1:30, not 25:30) or to 7:00 a.m. the next (9:00). A
    shift that was open keeps "earlier than the entrada = next day". Picking the entrada's own time on a same-day shift
    still shows "La salida debe ser después de la entrada." (it isn't moved 24 h ahead).
  - "+1 día" reads as the board: "6:00 a.m. +1 día" in rows and the diff, and next to the Salida picker ("+2 días",
    "+3 días" for longer).
  - The sheet's unchanged line reads "Duración" (no "· pago") for a fixed salary or no rate; the error sits above the
    paid-week line, as drawn.
  - The open-shift footer sentence is hidden for a fixed salary.
  - In "Todas", a person who worked at one store only reads "· solo en {sucursal}"; two or more read "· las dos
    sucursales" / "· las {n} sucursales" from the stores worked.
  - "error de Square": a card "No se pudo cargar de Square" with the reason ("Square no respondió. Intenta de nuevo en
    un momento.") and Reintentar, for the team and the summary.
  - Checked: after a saved edit or delete the app refetches the summary **and** active shifts, so "En turno ahora" and
    the chip dot update (`refetchAfterChange`).
  - Compared with the board's new states: "ajustar turno abierto" (switch, no salida row) and "cambios · salida al día
    siguiente" match; persona Nohemi matches after the fixes above. Left as is: the board's entrada and salida are
    tap-to-bump fields with no date (the app uses iOS time pickers), and the board shows the "sin tarifa" note for a
    fixed salary too (the app hides it: the rate doesn't change a fixed salary).

- **403 reason (reviewer, after ops 326237d):** `.unauthorized` now carries the server's message (`message: String?`).
  A 403 keeps its Spanish reason, so Nómina shows "Tu rol en esa sucursal no permite esto" (ops #20, a manager who is
  only a cashier at the shift's store) or the store check's own line; with no body it falls back to "No tienes acceso a
  esta sucursal.". Every other screen gets the server's text through `errorDescription` ("Acceso no autorizado" when
  there's none). Por pagar's payroll 403 keeps its own, more useful line. Nothing branches on the text.

## Decisions after the build (Fredy, 2026-12-02)

- A fixed salary in Mes and Rango shows "—" (no proration). Confirmed.
- "Revisar turnos" in Por pagar's pay sheet opens Nómina on that person and that week: `PayDraft.reviewTarget` (the
  first person still checked, else the first; the occurrence's week) and `NominaStart.make` (that person if they have a
  chip, else the first chip; the week as `NominaPeriod.containing`, so last week is "Semana pasada"). `NominaView` takes
  `initialMemberId` and `initialWeek`; from Más it opens on the first chip and this week.
- (2026-12-01, with the board sync, canvas 59de776) A person out of payroll (`included: false`, e.g. Nohemi): the
  caption is "Horas × tarifa", and the "también trabajó" note ends after the hours and amount, with no "Eso se carga
  a …".
- (2026-12-01) A fixed salary in Mes and Rango: "Sueldo fijo" over "—", and the facts line drops "· sueldo fijo"
  (Semana keeps it).
- (2026-12-01) A period with no shifts hides the totals card: only "Sin turnos en este periodo" shows (the card stays for
  the owner when the only shifts are at the other store, for the note).

## Open items

- Step 9 simulator smoke (coordinator): owner, manager, accountant; light and dark; offline with and without a cached
  period; Square sandbox shift edits (add a salida to an open shift, next-day salida, delete).
- Step 10: `graphify update . --force` done with this build; `/tdd-review` and a `swift-concurrency-pro` pass still open.
- Low: the "En turno ahora" durations and open-shift costs are as of the last load (no timer, by D4/D9); pull to refresh
  updates them.
- Low: someone with hours at the store but no Square assignment and not clocked in has no chip (same as S23).
- Low: two people editing the same shift: the last save wins (ops PUT writes with the version it just read).
- Low: `ExpenseFormView` still loads payroll through the old `PayrollViewModel` (Double money); redo with that form.
- Low: a 401 or 403 without a body reads "No tienes acceso a esta sucursal." in this screen (`.unauthorized` is shared).
- Note (ops 326237d): GET /labor/team-members now trims a manager's staff and `locations[]` on the server, so D1's
  client-side filter is a no-op. Left in place.
- Low (L4, review): a shift the app can't decode (no readable start) is dropped from the summary instead of failing
  it, so the rows (and the total) could miss it silently.

## Not in this epic

- Paying payroll (S21 Por pagar, S22 Nuevo gasto) and who is paid how (S23 Recurrentes › Nómina); no links from Nómina
  to them beyond the fixed-salary note's text.
- Creating a shift (clock in for someone): Square only.
- Moving a shift to another day, breaks, job titles, the rate itself (Square › Personal).
- Whether a week was already paid (a paid flag per person and week would need an ops ask).
- The accountant's whole-business payroll (ops #19/C5) and the manager's cross-store read (#20): both waiting on Fredy.
- Redoing `ExpenseFormView` (still uses `PayrollViewModel` to fill payroll notes).
- The widget and local notifications (S25).

## Forgotten shifts (Fredy, 2027-01-01)

- [x] A shift nobody closed ends by itself 24 h later. Correcting its salida gave "+1 día" or "+2 días", because the
  picked time went to the day closest to that automatic close. It's now the first time after the entrada.
  (`ShiftEdit.setSalida`, `fix/forgotten-shift-close`)
- Limit: a shift that really lasted more than 24 h can only keep its original salida or end within 24 h.
