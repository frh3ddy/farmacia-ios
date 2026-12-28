# Design files from farmacia-design

The design source is the `farmacia-design` repo (`~/dev/farmacia-design`), not the claude.ai canvas anymore (the canvas
is frozen at Version 292). The files here are copies made by `npm run sync-ios` in that repo; don't edit them here. To
change a board, change it in farmacia-design, run its check, then sync. Each sync is noted in `tasks/ios-handoff.md`.

- `tokens.json`: colors (Piedra = light, Noche = dark; Nieve isn't used), type, spacing, radius, elevation.
  `Palette` in FarmaciaKit must match it (a test reads this file).
- `boards/<Board>.dc.html`: each board's source. It is readable as is: the markup and inline styles give layout, sizes
  and copy; the script at the bottom gives the states by role (`rol`), the sample data and the copy that changes with
  state. To see it rendered, open the same file in farmacia-design (it opens straight in a browser there) or use its
  viewer (`npm run view`). Which boards are copied is listed in farmacia-design's `scripts/sync-ios.json`.
- `boards/<Board>/<Board>-<rol>-<theme>.png`: each board per role, in Piedra and Noche, 402×874 at 2× (simulator
  screenshots are 3×; scale them down to compare). Other states (estado…) are in the source; render them in the viewer.

The rules for building a screen with them are in `design-language.md` (forms: `form-screen-style.md`).

How the app uses them:
- Colors: only through `Color.ds.<token>`; no hex in views.
- Type: the boards' px sizes are the default-size look. The app uses Dynamic Type text styles that match them at the
  default size; numbers use the system monospaced font (SF Mono, `.monospaced()`), not Geist Mono.
- Spacing and radius: `DS.Spacing` / `DS.Radius` values from `tokens.json`.
- Elevation is a 0.5 pt `line` hairline. Real shadows only on sheets and the tab bar (the system draws those).

Known mismatch: some boards use their own sizes where `tokens.json` lists a type style (for example the section-head cap
label is 11 px `muted` on the boards, `ios-cap` is 8.5 px `faint` in the tokens). The board wins for its screen. Note
each one in `tasks/ios-handoff.md` so it gets fixed in farmacia-design.
