# Form-screen style (Nuevo producto / Editar producto)

What Fredy liked on Editar and what we carried into Nuevo producto (2026-12-11). Apply the same to each screen when it gets its redesign (Recibir, Ajustar, Proveedores, Gastos…).

## Layout
- One `ScrollView` > `VStack(spacing: DS.Space.rowGap)` (7) with `.padding(.horizontal, DS.Space.gutterDetail)` (12) and `.padding(.top, 6)`. Same on both screens: the airy feel is not bigger gaps.
- **Section headers split the cards**: `SectionHeader("…")` (ALL-CAPS `CapLabel` + hairline) before each group, with `.padding(.top, -DS.Space.s1)` on the first one under a card. Nuevo: Precio y costo, Clasificación · opcional, Información. Editar: Clasificación, Información, Precio y costo. Show a header only when its group shows (no empty "Información").
- One card per idea (`dsCardBackground`, `DS.Space.s5` inside padding); a small `CapLabel` over the value, not a form row with a trailing label.
- Folded/secondary cards (Sucursales y Square, SKU y descripción) go last, collapsed.

## Text
- Values are `Color.ds.ink`; helper lines `ds.muted`; `ds.faint` only for hints and captions. Placeholders use `ds.muted` (the default prompt grey read as dimmed).
- Name field: `.title3.weight(.semibold)` once it has text, but the **empty prompt is `.body`** (the big prompt looked oversized):
  `.font(name.isEmpty ? .body : .title3.weight(.semibold))`. A `Text` prompt ignores `.font`, so switch the field's font instead.
- Captions `.caption`; section/cap labels come from the components, not ad-hoc fonts.

## Controls
- Primary action: `PrimaryActionBar` (always ink) (46pt, plain style); one line of summary above it ("Falta: …"); never taller.
- Cancel is a pill in the nav bar; present with `.fullScreenCover(item:)` for create/edit flows (no swipe-down), sheets only for small pickers.
- Steppers/clear buttons: frame + background + `contentShape` inside the Button label (hit-test), `clearable: false` on quantity fields.
- Dismiss the keyboard (`focusedField = nil`) on taps that aren't typing (+/−, quick adds, picker links).
- "+" (new category/subcategory) trailing the picker, icon-only with an accessibility label, 44pt.

## Check before calling a screen done
Dark/light, the largest Dynamic Type size, an empty and a filled state side by side (filled looks darker: that is content, not style), keyboard up.
