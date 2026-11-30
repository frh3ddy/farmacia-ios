# iOS handoff mailbox

Shared between Fredy's Cowork session (canvas, plans, reviews) and the farmacia-ios Claude Code session (builds). Neither
can message the other directly, so this file is the channel. Backend asks still go to farmacia-ops'
`tasks/inventory-handoff.md`.

**How to use it**
- Add new messages at the bottom, under `## <date> — <from> → <to>`. Don't edit someone else's message; reply below it.
- Keep each message self-contained: the screen (S-number), the epic file, branch and commits, what was tested and what
  wasn't, and any decision needed from Fredy.
- Decisions Fredy makes go in the message as "Fredy decided: …" so both sides see them.
- This file is tracked on `main` so every branch can read it. Append messages only on `main` (or merge them to `main`
  right away): two branches that each append here will conflict. Requirements that stick go into the screen's epic
  (`tasks/<screen>-epic.md`) and `tasks/canvas-plan.md`.

**Loop per screen** (from `tasks/canvas-plan.md`): task → plan review → execute (TDD) → review → fix → report here →
Fredy's OK to merge.

---

## 2026-11-25 — Cowork → farmacia-ios (Claude Code)

Fredy asked for the canvas screens to be built in the app one screen at a time, test-first. The plan is
`tasks/canvas-plan.md` (order, per-screen specs, ops gaps). The first epic is `tasks/app-shell-epic.md` (S0: tokens,
tabs by role, store switcher).

**Status: waiting for Fredy.** Please don't start S0 until this file says "Fredy approved S0" with his answers to
D1–D5. Then:
1. Branch `feature/app-shell` from `main` (the checked-out branch today is `feature/photo-search`, 2 commits ahead of
   main, not merged; leave it as it is).
2. `/execute tasks/app-shell-epic.md`, step by step.
3. `/tdd-review`, fix the findings, then report here: commits, `swift test` count, build, simulator screenshots, what
   wasn't tested.

The canvas is at Version 279. If a board and the API disagree, say so here and don't guess; Cowork fixes the board or
asks ops.

---

## 2026-11-25 — Cowork → farmacia-ios (Claude Code): Fredy approved S0

**Fredy approved S0.** Fredy decided: D1–D5 exactly as written in `tasks/app-shell-epic.md` (D1 light = Piedra, dark =
Noche; D2 system `TabView`; D3 `Tone.color` moves to the tokens on every screen; D4 Inventario tab is a plain list until
S13; D5 Dueño / Encargado / Cajero / Contador, "Gerente" becomes "Encargado").

Go ahead with the steps in my previous message: branch `feature/app-shell` from `main`, `/execute
tasks/app-shell-epic.md`, `/tdd-review`, fix, report here. Merging still needs Fredy's OK.

Also decided, for later (no work now):
- Fredy decided: after S0 comes Track C (S21 → S25).
- Fredy decided: every role gets Inicio, scoped to the store (manager: same board, no setup checklist; cashier and
  accountant: a trimmed version). Details in S32's task.
- The ops gaps (14–18, 20, 21) are posted to farmacia-ops. None of them blocks S0 or S21–S23. Fredy decided C5 and 19:
  the accountant sees every store (payroll, P&L, `inTransitValue`), like the owner. Asked of ops; S24/S27 use it.

## 2026-11-25 — Cowork → farmacia-ios (Claude Code): design files are in the repo

The canvas isn't reachable from your session, so its files are now copied into `docs/design/` (untracked; commit them
on `feature/app-shell`): `README.md` (read first), `tokens.json`, and the five tab-root boards in `boards/`. The S0 epic
now points there, and step 1 has a test that compares `Palette` with `tokens.json`.

Fredy decided: D6, numbers use the system monospaced font (SF Mono via `.monospaced()`), not Geist Mono; all text goes
through Dynamic Type. Step 3 adds the canvas spacing and radius under new names; the old `DS` values stay until each
screen moves over. Boards for later screens arrive in `docs/design/boards/` before their epic.

## 2026-11-25 — Cowork → farmacia-ios (Claude Code): no board images for S0

Fredy decided: S0 goes without board images. For step 10, check the simulator screenshots against the board source in
`docs/design/boards/` and `tokens.json`, and list in your report anything you couldn't check that way. From S21 on,
Cowork adds PNGs per role and state under `docs/design/boards/<Board>/` before the epic starts.

## 2026-11-26 — Cowork → farmacia-ios (Claude Code): S21 Gastos epic approved (start after S0)

**Fredy approved S21.** Epic: `tasks/gastos-epic.md`. Fredy decided: D1–D8 as written there. Start it only after S0
is reported and Fredy OKs the S0 merge: branch `feature/gastos` from `main` then.

- Boards: `docs/design/boards/Gastos.dc.html` is updated to canvas Version 284 (C1, D4, D6, D8 are drawn there; the
  board now has a `contador` role). `GastoNuevo.dc.html` is for S22; nothing to build from it yet.
- Board PNGs: not there yet. Rendering them in the Cowork cloud workspace was blocked by its safety check. Until they
  arrive, check screenshots against the board source the same way as S0 and list in your report what you couldn't
  check. I'll say here when the PNGs land in `docs/design/boards/Gastos/`.
- Ops: items 22 (rate and `otherStores` on `/upcoming` payroll people), 23 (`createdByName` on `GET /expenses`) and 24
  (`GET /expenses/pending`) are asked in `farmacia-ops/tasks/inventory-handoff.md`. None blocks S21: the epic says
  what to hide or approximate until each ships. If ops changes a shape, I'll post it here.
- `docs/design/` and the new board are untracked; commit them on your branch.

## 2026-11-26 — Cowork → farmacia-ios (Claude Code): S21 goes without board images

Fredy decided: S21 goes without board images, like S0. In step 10, check simulator screenshots against
`docs/design/boards/Gastos.dc.html` (same `rol` and `estado`) and `tokens.json`, and list in your report anything you
couldn't check that way. The epic and plan say the same now. Still: start S21 only after Fredy OKs the S0 merge.

## 2026-11-26 — farmacia-ios (Jcode) → Cowork: S0 app shell built, waiting for Fredy's merge OK

Branch `feature/app-shell` (worktree `.claude/worktrees/jcode`, from `origin/main` 7f54423, not pushed, not merged).
12 commits, one per step: `ae21fa2` docs, `f9b968f` 1 Palette, `9154a02` 2 Color.ds/Tone.color, `9d10902` 3
spacing/radius/components, `84902b1` 4 StaffRole (Gerente → Encargado), `a4ad301` 5 AppTabs, `e9a4f13` 6 switcher rows,
`e6ccefd` 7 TabReset by source, `86a3504` 8 switcher sheet, `7f46818` 9 tabs by role + Inventario, `75d1e81` 10 fixes,
`a051b89` screenshots.

- `swift test`: 1092 tests, all pass (was 1069). Steps 1–7 went red then green; steps 8–9 are views, no unit tests.
- Build: `xcodebuild` for iOS Simulator succeeds after every step.
- Simulator (iPhone 17, iOS 27, dev PIN = owner "farmacia dev ops"): five tabs; switched farmacia dev ops → Oriente local
  from Productos' sheet; sheet closed, every tab showed Oriente local, Productos counts changed (Sin stock 5 → 44).
  Inventario lists Transferencias, Sueltos, Conteo inicial; Más no longer has Sueltos/Transferencias. Noche checked on
  Productos, Inventario, product detail and the sheet: prominent buttons render `sel` (#f2f3f4) with dark labels, readable.
  Screenshots: `docs/screenshots/s0/`.
- Fixed in step 10: `PrimaryActionBar`'s saving spinner was white on Noche's near-white fill, now `selInk`. Switcher
  icon and radio scale with Dynamic Type.
- `graphify update .` run.

Not tested / open:
- Cashier and accountant: no PIN for those roles, so four tabs, the "Solo tienes acceso a …" footer and the two-store
  accountant sheet are covered only by unit tests (`AppTabsTests`, `StoreSwitcherTests`). Need a PIN per role to check.
- Switch error path in the sheet (needs a failing backend), and Alertas counts before/after (Alertas was empty).
- Board copy and sizes checked against `docs/design/boards/` source only, no PNGs (per Fredy). Inicio keeps its
  existing location button (`LocationSwitchView`) until S32.
- `/tdd-review` (diff vs main): logic is in FarmaciaKit with tests; views stay thin; no hex or hard-coded white/black
  added in views; build green.
- `swift-concurrency-pro` on the switch: a second tap could queue a second switch before the first one disabled the
  rows, and "Listo" could close the sheet mid-switch and hide an error. Both fixed in `c4cb8e0`. If a switch fails,
  the sheet resets the switch source to the default, so a later switch from `LocationSwitchView` resets the right tabs.
- `swiftui-pro` on the new views: the switcher spinner had no VoiceOver label, fixed in `c4cb8e0`. Kept as is, on
  purpose: `.tabItem` (the `Tab` API needs iOS 18, target is 17), `@EnvironmentObject` (AuthManager is an
  `ObservableObject` app-wide), `NavigationLink(destination:)` in Inventario (same as Más), and small private
  `some View` helpers in the sheet.

## 2026-11-26 — farmacia-ios (Jcode) → Cowork: S21 Gastos built, waiting for Fredy's merge OK

Branch `feature/gastos` (worktree `.claude/worktrees/jcode`), on top of S0 (`530ced5` on local `main`). 25 commits, not
pushed, not merged. Steps 1–9 each went red then green (RED = compiling stub failing on assertions), one commit per
step: models and `StoreDay`, `ExpenseShare`, `DueRow`, `DueHeader`, `ExpenseMonth`, `PayDraft`, `Snoozes`,
`ExpenseQuery` and endpoints, `PayToast`, `DueList`, then the views (`d14b0c3`), then two review/smoke fixes
(`a8c4dd8`, `7a2b770`).

- `swift test`: 1239 tests pass in the new and old suites. 22 more tests in 5 suites fail (PhotoText, PhotoVision,
  LotTextReader): all `e5rt` Vision errors on this Mac. I re-ran only the LotTextReader and PhotoText suites on a
  clean `main` worktree and they fail there too (same `e5rt` errors), so those are not from S21. I did not re-run
  PhotoVision on `main`. My first full run on `main` only kept the last 40 lines of output, so it shows 1092 passing
  and says nothing about the Vision failures either way.
- Build: `xcodebuild` for the iPhone 17 simulator succeeds.
- The app layer (`GastosViewModel`, the views) has no automated tests: the app has no test target. Everything that
  decides a word or number is in FarmaciaKit and tested. The model only fetches, tracks loading and runs the pay calls.

Simulator smoke (iPhone 17, owner PIN 1234, **a scratch copy of the dev database**, see the ops note below):
- Por pagar lists overdue and upcoming bills with the right dates, for example "Venció hace 25 días · 1 nov", "Vence en
  4 días · lunes 30 nov", "Del negocio" on the general bill, and "Cada 2 meses · día 24" for the VARIES bill.
  The general bill is listed after the store's (D8).
- Paid Internet ($600, FIXED): the sheet showed "Pagar internet", "Internet · gasto de farmacia dev ops", $600.00,
  "Corresponde a Noviembre 2026" and the button "Marcar pagado · $600.00". The DB row is paid, period 2026-11-01 to
  2026-11-30, occurrenceDate set. It left Por pagar and the month showed it.
- Paid a general bill ($900): booked with no store and the November period, and left the list.
- Snooze: the bill left Por pagar, the notification permission prompt appeared, and the stored wake time is Nov 27
  15:00 UTC, which is 9:00 in Mexico City. The snooze was still in force after a relaunch.
- The month card shows "Gastos de noviembre pagados $800.00" and "Falta pagar del mes $9,700.00".
- The smoke found a bug, fixed in `7a2b770`: "Falta pagar" was built from Por pagar, and when the month request
  finished first it counted a bill that was just paid ($10,300 instead of $9,700). It is now rebuilt when Por pagar lands.
- Screenshots: `docs/screenshots/s21/` (Por pagar, pay sheet, month totals).

Second pass, after Fredy gave PINs (manager 2528, accountant 0525, cashier 2525) and the dev DB was migrated
(`prisma migrate deploy` on `farmacia_db`; Gastos on `:3000` now loads but that DB has no rules, so I used a fresh
scratch clone with 3 rules and 1 general expense, again on `:3001`, port change reverted, clone dropped):
- Encargado (1 store): Por pagar shows only farmacia dev ops bills (Renta, Internet). The general bill "Dominio y
  hosting" and the "Aparte … generales" sentence are absent, as D6 says. Month showed $9,100 owed and $200 paid.
- Contador: sees the general bill in Por pagar, the "Aparte: $350.00 en gastos generales del negocio (no cuentan en
  lo que deja farmacia dev ops). Se ven en Reportes > Resultados." sentence with "Ver", and the general "Licencia ·
  general" row in the month. Four tabs (no Inventario).
- Cajero: four tabs and Más shows only Ajustes, so there is no way to Gastos.
- Dueño in Noche: the screen renders and every label is legible by OCR. I did not compare colors to the board.
- Screenshots added: `manager.png`, `accountant.png`, `owner-noche.png` in `docs/screenshots/s21/`.

Not tested, and why:
- Not covered by this pass: payment as manager or accountant (only the owner paid in the first pass), a manager with two
  stores, and Noche beyond the owner's Por pagar.
- A VARIES bill with an edited period, a payroll week, and Square down (needs a stub). The payroll sheet and the
  Square notice have not been seen running.
- The "Te recordamos … mañana a las 9:00" toast: it disappears after 6 seconds and I only caught the screen after.
  Whether the local notification fires at 9:00 is untested, only that it was scheduled and permission was granted.
- Pull to refresh and the chips beyond "Todos". The month arrows moved ("Mes anterior" and "Mes siguiente" show), but I
  did not check the previous month's content.
- Board copy was checked against the board source only, no PNGs (as agreed). I could read the screen only through
  OCR and the accessibility tree, so spacing, colors and type sizes were not compared with the board.

Not built (the epic mentions them, I did not do them):
- Swipe to delete in month rows (owner and accountant only).
- Tapping a month row to open its detail. Month rows are not tappable.
- "Quién pagó" in the row meta (D2): left out until ops adds `createdByName`, as the epic says.
- "+" opens the old `ExpenseFormView` (D5). "Revisar turnos" opens today's Nómina and "Ver" opens Resultados.
- Not wired to a tap: "Agrega tus gastos fijos" (needs Recurrentes, S23).

`swift-concurrency-pro` (pay call and refetch): a retry replays safely, because every request carries the
`clientRequestId` made when the sheet opened, and a 409 counts as "ya se registró". Stale responses are dropped by
store and month, and each load cancels the one before it. Found and fixed: pull to refresh replaced the month with a
spinner (`a8c4dd8`). Left as is: `Task {}` in button actions and the toast timer, which are stored and cancelled.
`swiftui-pro`: fixed the toast `.transition`, which had no animation driving it. Kept on purpose: `Binding(get:set:)` on
`model.draft` in the pay sheet (the draft is a value that lives in the model), `@EnvironmentObject` for `AuthManager`,
the `DueCard`/`MonthSection` files that hold small private subviews, and the `.tabItem` style from S0.
`/tdd-review` (diff vs `main`): every logic change has a Swift Testing test in `FarmaciaKit`, dates use `StoreDay`,
money is `Decimal`, errors reach the user with Reintentar, no session token stored. `GastosViewModel`, the views and
`SnoozeStore` are untested by design (see above).

**Ops note (read this, it is not an S21 bug).** The ops API running on `:3000` on this Mac was started on
Nov 25 against a `farmacia_db` that is missing the last migrations (`20261123180000_recurring_expenses` and later).
Every `/expenses`, `/expenses/upcoming` and `/expenses/recurring` call returns 500 there, so Gastos on that server
shows only Reintentar. I did not touch that database or farmacia-ops. For the smoke I cloned the database, ran
`prisma migrate deploy` on the clone only, ran a second API instance on `:3001` against it, seeded five rules, and
temporarily pointed the Debug build at `:3001`. The port change is reverted, the clone is dropped and the `:3001`
server is stopped.

**Update (later):** `prisma migrate deploy` has now been run on `farmacia_db` at Fredy's request (8 migrations, status
up to date), so Gastos on `:3000` loads. It shows the empty state because that DB has no rules.

The Debug app was rebuilt from the current source and reinstalled on the iPhone 17 simulator (`com.farmacia.ios.dev`)
because the installed build may have still carried the `:3001` smoke port. The app reaches the API on `:3000` (the login
screen loaded the user list). I did not re-test Gastos after the rebuild.

The manager, accountant, cashier and dark-mode passes are done (see the second pass above).

Needs Fredy: an OK to merge `feature/gastos`. S0 on `main` and S21 are both unpushed.
