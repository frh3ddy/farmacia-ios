# Role and design check (2026-12-27)

Fredy: go through the app as each role, and fix what doesn't follow one design language. Design answered from its README and boards.

**One rule each**
- Blue only means selected (tab bar, checkmarks). Actions, links and toolbar icons are ink; "+" is a filled ink circle; a switch that is on is green.
- An amount on its own is in SF Mono (the boards' `.num`); a line that mixes words and numbers keeps the text font with aligned digits (`.tnum`).
- A sheet or form that saves has the full-width ink button at the bottom (`PrimaryActionBar`); one that only picks or informs has "Listo".

**Fixed**
- [x] Nómina: the loading card and text had no side margins
- [x] Movimientos: an opened box said "Break bulk: 1 box(es) -> 20 loose units"
- [x] Productos: search, headings and category tiles line up; tile text no longer touches the edge
- [x] Ajustes opens the same store sheet as the other screens (`LocationSwitchView` and `TabReset` are gone; every tab is rebuilt)
- [x] Dispositivos (partly in English), lot detail, sync problems, archive, merge, pause, new category and transfer sheets
- [x] The app is declared as Spanish: dates and iOS's own buttons no longer follow an English phone
- [x] The price label said USD (Square's account); "1 uds" is "1 ud"
- [x] Cashier and accountant: no Ajustar/Recibir in a product's quick view and no Actividad card (the server refuses both)

**Checked on the simulator:** owner (both stores), manager, accountant, cashier; dark mode and large text on the main screens.

**Open**
- [x] `InitialSetupView` (the first setup of a new business) in the app's design (2026-12-27, with `SetupForm`); checked against a local stand-in, never on the real server
- [x] A cashier no longer sees a product's Descripción, where costs were typed by hand (Fredy, 2026-12-27)
- [x] The description is no longer saved on the phone, like cost; what was saved is cleared at the next sign-in (branch `fix/description-cache`)
- [x] Server: a cashier is no longer sent the description, live (ops 2fa7bbe)
- [ ] Nómina with data as manager: Square doesn't answer on the local server
- [x] Dispositivos marks the phone in use ("Este teléfono"), and its confirmation says it signs out right away (Fredy, 2026-12-27; branch `feature/this-phone-mark`)
- [x] Server: `isCurrent` in GET /auth/devices, live (ops 2fa7bbe); mark, both confirmations and deactivating this phone checked on the simulator
- [x] Reviewer approval of 3ff76ae; its four small findings: Nómina's Reintentar in dark mode, the supplier checkmarks, the
      warning when deactivating the phone in use; date pickers in dark mode were already right
- [x] Merged (PR 46, a55b111)
- [x] The design language is written down: `docs/design/design-language.md`, linked from CLAUDE.md
- [x] Dispositivos lists every store the owner has, by store: in Oriente it said there were none, because the phones were activated in Lolita (Fredy, 2026-12-27; branch `fix/devices-both-stores`)
- [x] PIN screen: the keypad sits right under the text, both centered, instead of at the bottom (Fredy, 2026-12-27)
- [ ] Phone check
