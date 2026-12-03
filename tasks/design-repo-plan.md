# Plan: move the canvas and the design system into `farmacia-design`

**Status:** draft for Fredy's review (2026-11-30). Nothing built.
**Decided (Fredy, 2026-11-30):** the repo replaces the canvas as the design source; the canvas is frozen at
Version 292. The repo is a new folder, `~/dev/farmacia-design`, next to `farmacia-ios` and `farmacia-ops`.

## What moves, what doesn't

From the canvas `https://claude.ai/artifact/S2rSxJYvnxjPxhqnFWkHFJ` (Design, Version 292):
- the 40 boards (`project/*.dc.html`), byte for byte;
- `canvas.json` (titles, order, positions; the viewer reads it).

From the design system `https://claude.ai/artifact/QejPWvGPk8yKs2uE98RHdq` (Inventario):
- `README.md`, `design-system.json`, `tokens.json`, `sucursales.md`;
- `components/*` (17 components: `README.md` + `preview.html`, and `bundle.css`), `assets/Icons/README.md`;
- `fonts/` (Geist Mono, Instrument Sans: both SIL Open Font License).

Not copied: everything under `artifact-type/` and the `SKILL.md` files. That is claude.ai's editor, its runtime
(`dc-runtime.js`, `support.js`) and its guides, not Fredy's work, and it doesn't belong in his repo. The canvas's
`ds/inventario/tokens.json` is the same file as the design system's (same sha256), so it is kept once.

What is lost: the canvas's visual editor, comments, version history and thumbnails. Git replaces the history; boards
are edited as files by Claude Code.

## Layout

```
farmacia-design/
  CLAUDE.md               how to work here: board format, project rules, workflow
  README.md               what this is, how to run the viewer
  boards/                 40 *.dc.html + canvas.json (+ support.js, our runtime, so ./support.js resolves)
  design-system/          README, design-system.json, tokens.json, sucursales.md, components/, assets/, fonts/
  viewer/                 index.html: board grid from canvas.json, one board at a time, controls for every enum prop
                          (theme, rol, estado…), links between boards keep theme and rol
  runtime/                our own .dc.html runtime (template → React 18.3.1), with unit tests
  scripts/check.mjs       Playwright: every board × every enum value renders, no console errors, no {{hole}} left
                          empty, every href to a board exists
  scripts/snap.mjs        PNGs per board, rol and theme, 402×874 at 2×, for comparing with the simulator
  scripts/sync-ios.mjs    copies chosen boards and tokens.json into farmacia-ios/docs/design
  package.json            react, react-dom (pinned), playwright (dev)
```

## The runtime

Written from scratch, from what the boards use (not from claude.ai's code): `<x-dc>` template with `<helmet>`;
`{{ path }}` holes (dotted lookups only); attribute rules (literal string, whole hole = raw value, mixed =
string); `onX="{{ fn }}"` events; `<sc-if value>`, `<sc-for list as>` with `$index`; (`<dc-import>` dropped in step 3: no board uses it);
the `text/x-dc` script with `data-props` (defaults, enum options) and `class Component extends DCLogic` (props,
state, setState, forceUpdate, React lifecycle, `renderVals()`); links to other `.dc.html` files. Unknown or empty
holes are flagged so `check.mjs` can fail on them.

## Steps (each one reviewed, then Fredy's OK before the next)

1. **Folder.** Fredy creates `~/dev/farmacia-design` (empty) and connects it to this session.
2. **Export.** Download the files above from the two artifacts, check every sha256 against the artifact listing,
   `git init`, commit "export canvas v292 and the Inventario design system". Nothing edited.
3. **Runtime**, test-first: parser and renderer tests on small fixtures (holes, attributes, events, sc-if, sc-for,
   dc-import, state updates), then the viewer.
4. **Check all 40.** `check.mjs` over every board and every enum value; fix the runtime until all pass. Compare five
   boards (Mas, Gastos, GastoNuevo, Recurrentes, Escanear) side by side with the canvas in the same rol and theme.
   **Decided (Fredy, 2026-11-30):** in `sc-if`, a missing property on a list item counts as false (Inventario's
   `t.iAdj/iTr/iBox/iRecv`, MovTienda's `l.retry`); an unknown top-level name is still flagged. Boards stay unchanged.
   Step 7 done: `npm run sync-ios` (boards in `scripts/sync-ios.json`); iOS docs point at farmacia-design; handoff
   note sent. Fredy decided: iOS commits `docs/design/` on a branch from `main`, not on `feature/photo-search`.
   Step 6 done: CLAUDE.md (board format, rules, workflow) and README.md.
   Step 5 done: `npm run snap` → out/snaps/<Board>/<theme>_<rol>.png (246 PNGs). For step 7: names have spaces and
   "·" (slugify for sync-ios?); simulator shots are 3×, downscale to compare.
   Step 4 done at `cdd27e2` (40/40 boards, 303 renders); Fredy compared the five boards with the canvas: all good.
   Step 3 done at `a82dfdf`: `runtime/dc.js` (26 tests), React 18.3.1 vendored in `runtime/vendor/`, `viewer/`.
5. **PNGs.** `snap.mjs`; this also unblocks the per-role PNGs the canvas plan dropped in S0 (step 0).
6. **CLAUDE.md and README.** The board format in our own words; the rules from `canvas-plan.md` (Spanish copy word
   for word, roles from the API, store in session, tokens only, numbers add up, the boards' "today"); the workflow:
   edit a board → `npm run check` → `npm run snap` → `npm run sync-ios` → note in `farmacia-ios/tasks/ios-handoff.md`.
7. **Cut-over.** `farmacia-ios`: `docs/design/README.md` and `canvas-plan.md` step 0 point at `farmacia-design`;
   boards and `tokens.json` there become synced copies (the Palette test keeps reading `docs/design/tokens.json`).
   Mailbox note to the iOS session. The canvas is left as it is (frozen at 292).
8. **GitHub (optional, Fredy).** Private repo `frh3ddy/farmacia-design`, pushed from his Mac.

## Found while planning

- `farmacia-ios/docs/design/boards/Gastos.dc.html` (42,785 bytes) is older than the canvas's (43,806 bytes, v292). The
  other seven copies match the canvas. Step 7's sync will update it; I'll diff the two and say whether S21 (merged)
  misses anything.
