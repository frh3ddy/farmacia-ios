# Design files from the canvas

Copied from the Inventario canvas (claude.ai design artifact, Version 279; Gastos from Version 284) so the app build can read them. The canvas is
the source; these are copies. Cowork refreshes them when a board changes and says so in `tasks/ios-handoff.md`.

- `tokens.json`: colors (Piedra = light, Noche = dark; Nieve isn't used), type, spacing, radius, elevation.
  `Palette` in FarmaciaKit must match it (a test reads this file).
- `boards/<Board>.dc.html`: each board's source. It doesn't render outside the canvas (it needs the canvas runtime),
  but it's readable: the markup and inline styles give layout, sizes and copy; the script at the bottom gives the
  states by role (`rol`), the sample data and the copy that changes with state. Boards are added as each screen's epic
  is written.
- `boards/<Board>/<Board>-<rol>-<theme>.png`: board images per role and state, 402×874 at 2×, if a later screen gets
  them. S0 and S21 have none (Fredy, 2026-11-26): check against the source instead.

How the app uses them:
- Colors: only through `Color.ds.<token>`; no hex in views.
- Type: the boards' px sizes are the default-size look. The app uses Dynamic Type text styles that match them at the
  default size; numbers use the system monospaced font (SF Mono, `.monospaced()`), not Geist Mono.
- Spacing and radius: `DS.Spacing` / `DS.Radius` values from `tokens.json`.
- Elevation is a 0.5 pt `line` hairline. Real shadows only on sheets and the tab bar (the system draws those).

Known mismatch: some boards use their own sizes where `tokens.json` lists a type style (for example the section-head cap
label is 11 px `muted` on the boards, `ios-cap` is 8.5 px `faint` in the tokens). The board wins for its screen. Note
each one in `tasks/ios-handoff.md` so Cowork can fix the tokens.
