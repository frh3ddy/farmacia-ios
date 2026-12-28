# Design language of the app

Read this before building or restyling a screen. It says which rule applies and which shared piece already does it.
Where each rule comes from: the boards (`README.md` here) and Fredy's decisions. A board wins for its own screen, except
where Fredy decided otherwise (see "Decided by Fredy"). Create and edit forms have their own guide: `form-screen-style.md`.

## Color: `Color.ds.*`, never a hex or a system color

| Use | Token |
|---|---|
| Screen background, card | `paper`, `card` |
| Text: main, helper, hint | `ink`, `muted`, `faint` |
| Anything you tap to act: buttons, links, toolbar icons | `ink` |
| **Selected**, and nothing else: tab bar, checkmarks | `sel` (blue in light, near white in dark) |
| Good, attention, bad | `ok`, `low`, `out`, through `Tone` (`.positive`, `.caution`, `.critical`) |
| A switch that is on | `ok` (set once for the whole app in `MainTabView`) |

- Status color comes from what it means (`Tone`), chosen in FarmaciaKit where a test covers it, not in the view.
- Selected always needs a shape too (checkmark, filled circle, background): in dark mode `sel` is the same color as `ink`.
- Never color alone: a status also says it in words or with a symbol.
- Exceptions on the boards: pale blue note boxes and the Horas pico heatmap.

## Text and figures

- Dynamic Type styles only (`.subheadline`, `.caption`…), no fixed sizes. Every screen must work with accessibility-large.
- An amount on its own: SF Mono, `.monospaced()`. A line that mixes words and numbers: the text font with `.monospacedDigit()`.
- Group titles: `SectionHeader("…")`, or `CardHeader(title:)` when something sits at its right. Always above the card, never inside it (`TitledCard` does both). Not a font of your own.
- Units: `Units.text(_:)` ("1 ud", "3 uds"). Days: `LocalDay`. Expiry: `Expiry`. All in FarmaciaKit.
- Copy is Spanish, short, and says what happens next. An error says what to do next.

## Layout

- White cards on `paper`: `DSCard` or `.dsCardBackground(radius:)`. One idea per card. `CardRule` between rows.
- A 0.5 pt hairline instead of a shadow. Only sheets and the tab bar have shadows, and the system draws them.
- Spacing from `DS.Space`; side margin `gutterList` (16) on lists, `gutterDetail` (12) on details. Radius from `DS.Radius`.
- Touch targets at least `DS.minTapSize` (44).
- The store's name appears once per screen.

## Which piece to use

| For | Use |
|---|---|
| A pushed screen with an intro and cards | `AlertListScreen(title:intro:reload:)` |
| A row that opens a screen | `LinkRow`; in Más and Reportes, `MenuRow` |
| A short tag ("Este teléfono", "Aquí") | `ToneBadge` |
| A state with a dot or symbol ("Sincronizado") | `StatusLabel` |
| How the last action went, over a list | `ResultCard` |
| A short confirmation after saving | `ToastBanner` |
| First load | `SkeletonCard`, shaped like what will appear, so nothing jumps |
| Loading failed | `RetryCard`; for a whole screen, iOS's own empty layout with a retry |
| Choosing the store / the period | `StoreSwitcherButton` / `PeriodStrip` |
| Typing money / a quantity | `AmountField` or `BoardMoneyField` / `QuantityStepper`, `RowStepper` |

## Buttons

- Saving: one full-width `PrimaryActionBar` at the bottom, always ink, with what's missing above it.
  If it hides while a field has focus, the top bar also has "Guardar" (see `ExpenseEditSheet`, `YastasSheets`).
- Any other filled button: `.inkProminent()`. A text link: `InkLinkLabel`. "+" in the bar: `ToolbarAddButton`.
- A sheet that saves uses the bottom bar; a sheet to choose or read closes with "Listo" in the corner.
- Create and edit open full screen with "Cancelar". Small choices open as sheets.
- Destructive: the action itself is red, in a confirmation that names what is affected. A row that only opens that
  confirmation stays ink ("Desactivar" in Dispositivos).

## By role

- Don't show what the person can't use: no dead buttons, and no request the server would refuse.
- A cashier never sees costs, nor a product's Descripción, Dinero detenido or Margen bajo. A manager never sees expenses or net profit in Inicio and Reportes.
- The rule is a tested function in FarmaciaKit; the view only asks it.

## Decided by Fredy (over the boards)

- Text sizes stay the app's own, not the boards' smaller ones.
- Money fields start empty, take cents, and the keyboard has a 00 key.
- A restyle never removes a function without asking.

## Before calling a screen done

Light and dark; large text; loading, empty and error; each role that can open it; keyboard up if it has fields.

If a rule changes, change it here in the same commit.
