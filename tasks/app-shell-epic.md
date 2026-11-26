# Epic S0: app shell from the canvas (tokens, tabs by role, store switcher)

**Branch:** `feature/app-shell`. **Plan:** `tasks/canvas-plan.md`. **Boards:** every tab root (`Inicio`, `Productos`,
`Inventario`, `Alertas`, `Mas`) for the tab bar and the store switcher, in `docs/design/boards/`; `docs/design/tokens.json`
for colors, spacing and radius. Read `docs/design/README.md` first.
**Status:** approved 2026-11-25. Fredy approved D1–D6. Ready for `/execute`.

Goal: every later screen sits in the canvas frame. Owner and manager get five tabs (Inicio, Productos, Inventario,
Alertas, Más), cashier and accountant four (no Inventario). Each tab root shows the store in session, and tapping it
switches the whole app. Colors come from the canvas tokens. Existing screens keep working as they are; they move onto
the new look one by one in S1–S38.

## Decisions (Fredy approved all as written, 2026-11-25)

- **D1. Palettes.** Light mode = Piedra, dark mode = Noche. Nieve isn't used. (The boards use Piedra; the app follows the
  phone's light/dark setting and has no theme picker.)
- **D2. Tab bar.** Use the system `TabView`. On iOS 26 it already draws the floating glass bar the boards show; on iOS
  17–25 it's the standard bar. A hand-drawn bar would lose VoiceOver, Dynamic Type and the iOS 26 accessory the app uses
  for the sync status.
- **D3. State colors everywhere.** `Tone.color` switches from system colors to the tokens (positive → `ok`, caution →
  `low`, critical → `out`, info → `sel`, neutral → `muted`). This changes the greens, oranges and reds on every existing
  screen at once, to the canvas ones.
- **D4. Inventario tab until S13.** It opens a plain list of the inventory screens that exist today: Transferencias,
  Sueltos, and Conteo inicial (owner). They leave Más for owner and manager. S13 replaces the list with the board.
- **D5. Role names.** The switcher shows the role at each store: Dueño, Encargado, Cajero, Contador. The boards say
  "Encargada"/"Cajera" for women, but the app has no gender field. Today's app says "Gerente" for MANAGER; this changes it
  to "Encargado" everywhere.
- **D6. Fonts.** Text uses the system font; numbers use the system monospaced font (`.monospaced()`, SF Mono), not
  Geist Mono. Both through Dynamic Type text styles that match the boards' sizes at the default size. (Fredy, 2026-11-25.)

## Steps

Logic steps run RED → GREEN → REFACTOR in FarmaciaKit (`cd FarmaciaKit && swift test --filter …`).

1. **Palette tokens (FarmaciaKit).** `Palette` with `piedra` and `noche`, each token as RGB(A) from `tokens.json`:
   paper, card, ink, ink2, muted, faint, line, line2, ok, low, out, sel, selInk, thumb, glass, alertWash. Plus
   `Contrast.ratio(_:_:)` (WCAG relative luminance).
   - given `docs/design/tokens.json` (read from the test via `#filePath`), every Piedra and Noche color token should
     equal the `Palette` value (catches drift when the canvas changes)
   - given `#eff0f2`, should parse to (239, 240, 242)
   - given black on white, should be 21:1; given white on white, 1:1
   - given ink, ink2, muted, ok, low and out on `card`, should be ≥ 4.5:1 in Piedra and in Noche
   - given selInk on sel, should be ≥ 4.5:1 in both
   - (documented, not asserted: `faint` fails body text; it's only for small uppercase labels)
2. **Colors in the app.** `Color.ds.<token>` built from `Palette` with a light/dark `UIColor` provider (Piedra / Noche).
   Accent = `sel`. `Tone.color` maps to the tokens (D3). No hex values in views.
3. **Spacing, radius and components (app).** Add the canvas spacing and radius from `tokens.json` under new names
   (`DS.Space.s1…s7`, `gutterList` 16, `gutterDetail` 12, `rowGap` 7; `DS.Radius.card` 12, `cardSm` 10, `ctl` 11,
   `chip` 8.5, `sheet` 22). The current `DS.Spacing`/`DS.Radius` stay until each screen moves over.
   **Card and section components:** `DSCard` (card fill, radius 12, 0.5 pt `line` hairline), `SectionHeader`
   (uppercase cap label in `muted` + hairline rule, as `.sechead` on the boards), `DSRow` (≥ 44 pt). Previews in light and
   dark. Text uses text styles (Dynamic Type), per `DesignSystem.swift`.
4. **Role in FarmaciaKit (migrate as touched).** Move the raw `EmployeeRole` enum (OWNER, MANAGER, CASHIER, ACCOUNTANT)
   into FarmaciaKit as `StaffRole`, with `.unknown` for any other value; `color`/`icon` stay as app extensions.
   - given `"MANAGER"`, should decode `.manager`; given `"AUDITOR"`, should decode `.unknown` instead of failing
   - given each role, `displayName` should be Dueño, Encargado, Cajero, Contador (D5)
5. **Tabs by role (FarmaciaKit).** `AppTab` (inicio, productos, inventario, alertas, mas) and `AppTabs.visible(for:)`.
   - given owner or manager, should be the five tabs in board order
   - given cashier or accountant, should be the four without Inventario
   - given `.unknown` or no session, should be the four without Inventario (least access)
6. **Store switcher rows (FarmaciaKit).** `StoreSwitcher.rows(locations:currentId:)` from the session's
   `availableLocations` (each with its role), in the server's order.
   - given two stores, should mark the current one selected and give each its own role label
   - given two or more stores, footer should be "Toda la app cambia a la sucursal que elijas: listas, alertas y movimientos."
   - given one store, footer should be "Solo tienes acceso a {nombre}. El dueño da acceso a otras sucursales."
7. **Tab reset after a switch (FarmaciaKit).** Today `TabReset` keeps the selected tab, because the switch screen lives
   there. A switch from a tab root's sheet must rebuild every tab, the selected one too (its root shows the old store).
   - given a switch from the sheet, should reset every tab
   - given a switch from `LocationSwitchView`, should reset every tab but the selected one (unchanged)
8. **Store switcher (app).** `StoreSwitcherButton` at the top of each tab root: the store name, accessibility label
   "Sucursal: {nombre}. Cambiar de sucursal". It opens a sheet with one radio row per store (name, role), the footer, and
   no tab bar. Picking a store calls `authManager.switchLocation(to:)`; rows are disabled while it runs; an error stays
   in the sheet in Spanish (`NetworkError`). Picking the current store just closes the sheet. `LocationSwitchView` stays
   in Inicio and Ajustes until S32/S33 replace them.
9. **Tab view (app).** `MainTabView` builds its tabs from `AppTabs.visible(for:)`, with the boards' labels and SF Symbols
   close to the board icons. Inventario hosts `InventoryHubView` (D4). Remove Sueltos and Transferencias from `MoreView`
   for roles that have the Inventario tab. `TabReset` uses step 7. Update the "at most 4 tabs" comment: five is still
   under the six that make iOS add its own More screen.
10. **Simulator smoke (critical flow: activation → PIN → location switch).**
    - Owner: five tabs; switch Oriente → Lolita from Productos' switcher; every tab shows Lolita; Alertas counts change.
    - Cashier: four tabs, the switcher footer says "Solo tienes acceso a …".
    - Accountant: four tabs; two stores in the switcher.
    - Dark mode on one tab root: Noche colors, no hard-coded white or black.
    - Screenshots of the tab bar and the switcher sheet, checked against the board source in `docs/design/boards/`
      (sizes, copy, colors from `tokens.json`). S0 has no board images (Fredy, 2026-11-25); list anything you couldn't
      check from the source in the report.
11. `graphify update .`, `/tdd-review`, specialist reviews (`swiftui-pro` for the views, `swift-concurrency-pro` for the
    switch call), fix the findings, report in `tasks/ios-handoff.md`.

## Not in this epic

- Redesigning any screen's content (S1–S38).
- The "¿Cómo funciona?" sheet (it ships with the first screen that links to it).
- Bienvenida (S36), Inicio for non-owners (open question in the plan, S32).
