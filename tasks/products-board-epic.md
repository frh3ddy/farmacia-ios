# Epic: Productos + Detalle de producto — build to the boards (S1, S2)

**Status:** PLAN, not started. Nothing below is committed to yet; decisions for Fredy are at the end.
**Branch:** `feature/products-board` from `main` (`e817fee`). The uncommitted `project.pbxproj` change on `main`
(`objectVersion` 56 → 60 plus reordering, written by Xcode) is not ours; leave it out of every commit.
**Boards (source of truth):**
- `docs/design/boards/Productos.dc.html` + 6 PNGs (S1). Synced, last changed 2026-12-05.
- `~/dev/farmacia-design/boards/Main.dc.html` + `out/snaps/Main/{piedra,noche}.png` (S2). **Not synced into this repo**
  (`scripts/sync-ios.json` doesn't list `Main`; frozen at canvas v292, Nov). Also missing here: `Precio`, `Proveedores`,
  `Lotes`, `Movimientos`, `Ajustar` (S5–S9, the detail's sheets).

## What the boards ask for vs. what the app has (from reading both; the audit in step 0 confirms it)

**Productos (S1)** — the board is a lookup screen: per-chip *headline* (big number + unit) and *context* line on every
row, a left rail on urgent states, a branch stock line ("Oriente 6 · Lolita 0"), filters (categoría, subcategoría,
atributos, proveedor), a sort menu, "N más fuera de Vencidos", a sync strip, and a **quick sheet** (medium → large
detent, ‹ 3 de 12 › paging through the list, "Ver todo" opens the full detail).
- Already in the app: chips by role, search-first start screen with Recientes, Ver todo, Archivados, sort on Ver todo,
  Tarjetas/Lista, sync row, the "producto creado" return.
- Not found in the app: per-chip headline/context lines, the quick sheet and its paging (rows push the full
  `ProductDetailView` via `NavigationLink`), category/attribute/supplier filters, "N más fuera de …".

**Detalle (S2)** — `ProductDetailView` was rebuilt to the v3 mockups (`product-detail-redesign-epic.md`), but the board
that Cowork drew afterwards differs in places I can see from the PNG and its text:
- Header: attribute **tags** ("500 mg + 65 mg", "Caja c/20 tabletas") under the name; the barcode on one line.
- Inventario: `24 uds` + `~2/día · cubre 12 d` (rate already on `StockAlert.rate`), "AQUÍ" tag, other stores as rows,
  **Traspasar** on a row that has stock to give.
- Precio / Costo side by side with pencils, `Margen 39% · $18.60 por unidad`, and **"Con el lote que sale ahora"**
  (margin at the next FIFO lot), a **stale-price** warning (price unchanged 6+ months while cost rose), supplier row
  with **MEJOR PRECIO** / "2 proveedores · ver precios".
- Expiry notice block with **Ver lotes**; lots with "SALE SIGUIENTE", value, expiry state, and the flow line
  "24 recibidas · 0 salieron · 24 quedan"; "Ver todos los lotes · N más".
- Detalles: **Nombre en ticket y Square**, Square sync; bottom bar Ajustar + Recibir, and a **"Más acciones"** sheet.

## Step 0 — audit and inputs (no production code)

0a. [x] Ask design to add `Main`, `Precio`, `Proveedores`, `Lotes`, `Movimientos` to `sync-ios.json` and sync (PNGs for
    piedra/noche exist already), plus `Productos` states I can't read from the HTML: `estado=` vencidos, porvencer,
    sinstock, bajo, riesgo, margen, pausados, archivados × dueño/encargado/cajero. Message goes in `tasks/ios-handoff.md`.
0b. [x] (Dropped 2026-12-25: every screen was compared with its board while it was built.) Screenshots of the **current app** (simulator, iPhone 17, local API, PIN 1234) of Productos (start, a chip, search)
    and a product detail, owner and cashier (PIN 2528), Piedra + Noche → `docs/screenshots/products-board/`. I take these
    myself with XcodeBuildMCP; no help needed.
0c. [x] (Dropped 2026-12-25: gaps were found screen by screen, with Fredy and design.) Script the gap check (per project rule, not an agent): `scripts/board-gap.sh` greps each board's copy strings
    (headlines, context lines, button labels) against `FarmaciaApp/` and `FarmaciaKit/` and prints the ones missing.
    Output becomes the checklist under "Gaps" below.
0d. [x] Data check against farmacia-ops (read the controllers, no guessing): which of these the products list already
    carries — expired **units** per product (the expiring endpoint has `expiredCount` batches), `par` ("normalmente
    tienes N"), idle days (`riesgo`), lost-sales $ (`StockAlert.priority`, ✓), `zeroSince` (✓), `pauseReason` (✓),
    category / subcategory / attributes / supplier facets on `GET /products`. Anything missing → ask in
    `farmacia-ops/tasks/inventory-handoff.md` before the step that needs it.

## Logic (FarmaciaKit, TDD — `cd FarmaciaKit && swift test`; view rules live here, not in views)

Red first for each; first test named.

1. [x] `ProductRowLine.headline(chip:facts:)` → `(pre?, big, unit, tone)`; `.context(chip:facts:role:)` → `(text, tone)`.
   Port `headline()` / `context()` from the board's script. First test: **given Vencidos and 3 expired units, should
   be "3" / "uds vencidas" / critical**. Then: Por vencer "N d para vencer"; Sin stock "d en cero" from `zeroSince`;
   Bajo "días de venta" from rate; Margen "39%"; owner sees "$X a costo · no vendibles", cashier "No vendibles ·
   regístralos como merma" (no money); a slow mover at 0 → "Se vende poco · no alerta", neutral.
2. [x] `ProductRowLine.topState(facts:role:)` — which state a row shows with no chip (the board's `ORDER`; margin hidden
   from non-managers; Sin stock only when the alert is real). First test: **given expired and out-of-stock, should
   pick Vencidos**. Also decides the left rail (urgent states only).
3. [x] `BranchStockLine.parts(current:stocks:)` — this store first, tone by its own alert; with more than 2 stores,
   "otras N". First test: **given Oriente 6 and Lolita 0, should read "Oriente 6 · Lolita 0" with Lolita critical**.
4. [x] `ProductPager` — position text "3 de 12", prev/next clamp, the list the sheet pages through is the visible list.
   First test: **given index 0 of 12, should have no previous and "1 de 12"**. Detent toggle lives in the view.
5. [x] `OutsideChipNote` — "1 más fuera de Vencidos" (matches for the search that the chip hides). First test:
   **given search matches 3 and chip keeps 2, should say "1 más fuera de Vencidos" with a Ver action**.
6. [x] `ProductFacets` (only after 0d): categoría → subcategoría → atributos, proveedor; `ProductListQuery` gains the
   params. First test: **given category "Curación", should add `categoryId` to the query**.
7. [ ] (Only `StalePrice`, a price unchanged for 6+ months after its cost rose, is missing. Built: `NextLotMargin`, `LotFlow`, tags, `CostRiseWarning`.) Detail rules (only the ones 0b/0c show are missing): `FifoMargin.next(price:lots:)` ("con el lote que sale
   ahora"), `StalePrice.isStale(priceChangedAt:costRaisedAt:now:)` (6+ months, never together with the low-margin
   warning), `LotFlow.text(received:out:remaining:)`, `ProductTags.from(name parts)` if the API gives parts. First
   test: **given price 48 and next lot cost 29.40, should be 39% / $18.60**.

## UI (SwiftUI — `swiftui-pro`; every new `.swift` registered in `project.pbxproj` by hand)

8. [x] `ProductRow` / `ProductCard`: headline right, context line, rail, branch line from steps 1–3. Dynamic Type
   (headline wraps below the name at accessibility sizes). Smoke: each chip as owner and cashier vs its PNG.
9. [x] `ProductQuickSheet` (pager, stock per store, Precio/Costo/Margen, Lotes + Actividad at large, Ajustar / Recibir en <tienda>, Abrir producto completo; Pausar/Reanudar stay in the detail): `.sheet` with `.presentationDetents([.medium, .large])` + `presentationBackgroundInteraction`
   so the list stays usable at medium; ‹ › paging (step 4); "Ver todo" / scrolling goes large; the full detail is one
   tap away. **Needs decision D1.** Mind the stacked-presentation memory: the sheet hosts Ajustar/Recibir, so those
   must open from the detail's single `DetailSheet` enum, not chained modifiers.
10. [x] Filters sheet + "N más fuera de …" row (sort menu on chips dropped with the chips; revisit if the board brings it back).
11. [x] Detail gaps from step 7 and 0c, one small commit each, in the existing extracted views
    (`ProductEconomicsBox`, `ProductInventoryCard`, `ProductLotsSection`, `ProductDetailsCard`).
12. [ ] (Only iPhone SE width is missing: no simulator of that size is installed.) Build, `swift test`, simulator pass on the critical flows (search → chip → sheet → receive from the sheet →
    list refreshes; owner vs cashier; Noche; iPhone SE width + largest Dynamic Type, which no earlier epic checked),
    README features, `graphify update . --force` if anything was deleted, close this epic's boxes with hashes.

## Status (2026-12-17)

- Done on `feature/products-board`: 0a, 0d, kit steps 1–3 (`5cc606f`: `ProductRowLine`, `ProductRowState.top/.rail`,
  `BranchStockLine`; 19 tests). Ops asked (facets, `typicalOnHand`) by message to farmacia-ops.
- `ddc744f` `ProductRowFactsBuilder`; `StockAlert.typicalOnHand` (ops has it locally on `feature/product-facets`, uncommitted). Row lines built into `ProductRow` (Lista only), checked in the simulator (owner, Sin Stock chip): headline, context, rail match the board; a slow mover at 0 shows no rail.
- Tarjetas (`ProductCard`) now has the line under the name and the rail. Seen on screen (owner, local API): Sin Stock, Por Vencer, Stock Bajo (with the real "normalmente tienes N") in Lista and Tarjetas.
- Open on row UI: branch stock line, "N más fuera de", the Vencidos chip and board chip names not wired; Vencidos / Sin venta / Margen / Pausados rows not yet seen on screen; cashier (PIN 2528) not checked; Noche and iPhone SE not checked.
- Was next: 0b screenshots + 0c gap script, then kit steps 4–5 (pager, "N más fuera de"), then row UI (step 8) which also
  needs the app-side mapping from `Product` + `ExpiringProduct` batches to `ProductRowFacts`.
- Kit suite: all pass except `PhotoTextTests` / `LotTextReaderTests`, which fail in this sandbox (Vision/ML runtime
  `e5rtError`), same with and without this branch's files.

- Board rebuild (`53e7b8e` + project-file registration): header with search + filter icon + active pills, start screen (Recientes,
  categories grid, Ver todo), `ProductBoardRow` (photo, tags, bold barcode tail, branch stock, price/costo, rail), Filtros sheet
  (state list with counts, category, subcategory, supplier). Seen on screen as owner: start screen, categories grid, Filtros sheet.
  Open: attributes (needs repeated `attr` in APIClient), Vencidos state, "N más fuera de", quick sheet, cashier/Noche/SE checks.
- Quick sheet slice 1: rows open `ProductQuickSheet` (medium/large, list stays live at medium): ‹ n de N › over the list on screen, stock per
  store (this store first, total), Precio / Costo / Margen (cost from `GET /products/:id`, owners/managers only; the list rows carry no cost),
  "Abrir producto completo" pushes the detail. `StorePace` (kit). Seen on screen as owner. Open: Lotes, Actividad reciente, Ajustar / Recibir en
  <tienda> + the bottom note (must open from one enum, not chained sheets), the "/mes" and "normalmente" lines only show where the server has them.
  Seen: a row said "Lolita 8 uds" while the sheet said Farmacia Lolita 18 (Tesalon) — check which one is stale.
- Quick sheet slice 2: Lotes (owner/manager, first 3, `QuickLotLine` kit rule) and Actividad reciente (first 3; receivings + adjustments only, no sales
  in the feed) at large; bottom bar with the store note, Ajustar (menu → adjustment sheet) and Recibir en <tienda> (full-screen cover), each presented
  from its own button so nothing stacks; after a write the sheet reloads and the list row follows. Seen on screen as owner: large layout, the Daño form and
  Recibir open from the sheet (no save made). Open: save a real adjustment/receiving from the sheet and check the row updates; cashier (no Lotes/costs).
- "N más fuera de X" (`OutsideChipModel` + kit `OutsideChipNote`): with a search and a state on, a second request (same search, no state, limit 1)
  gives the total; the row under the list reads "497 más fuera de Stock bajo" and a tap clears the state. Seen on screen as owner (Stock bajo + "tab":
  3 in the state, 497 outside; tap → 8 Tabcin rows). Also seen: the Stock bajo list with headline, context line, amber rail and costo. The list footer
  "Mostrando N de M" now hides while a state is on (M was the unfiltered total). Open: Vencidos state, attribute filters, cashier/Noche/SE checks.
- Role/theme/size pass (2026-12-18, simulator iPhone 17): **cashier (PIN 2528)** — no history or + buttons, no costo on rows, Filtros without Margen bajo / Sin venta /
  Archivados / Proveedor, quick sheet with Precio only (no Costo, Margen, Lotes). **Noche** — list, pill and quick sheet fine. **Largest Dynamic Type** — the row
  broke (name cut to a few letters, "días de venta" wrapping per letter); fixed: at accessibility sizes the price block stacks under the name and tag chips wrap
  (`FlowLayout`). No iPhone SE simulator installed (only iPhone 17-class widths); Inicio also breaks at that size (not touched here). Not seen: the quick sheet and
  Filtros at the largest size.

## Correction (2026-12-17, after Fredy's board screenshots)

I built the row lines on top of the **existing** screen (chips bar, Tarjetas / Lista toggle, `ProductRow`/`ProductCard`).
The board is a different screen. What it actually draws (Productos PNGs, `ninguno` and the sheets):
- **No chip bar and no Tarjetas/Lista toggle.** Header: title + store switcher, scan/+ pill, one search field with a
  **filter icon** (a badge with the count when filters are on). An active state shows as a dark "Vencidos ×" pill.
- **Start screen:** "RECIENTES" card of rows, then "EXPLORAR POR CATEGORÍA" (2-column grid with counts) and
  "Ver todo el catálogo · N".
- **Row:** a letter tile (no photo), name, attribute **tag chips** (10x10 cm · Estéril · 10 pz), the barcode with its
  last 5 digits bold + "Oriente 26 uds" (the branch stock line, amber when low), price in mono on the right with
  "costo $11.22" under it (owner / manager), amber/red rail on urgent rows.
- **Filtros sheet:** "Estado en Oriente" radio list with counts (Vencidos, Por vencer, Sin existencia, Stock bajo, Sin
  venta en 90 días, Margen bajo, Pausados, Archivados) + "Para actuar … usa Alertas", Categoría list, then attributes
  once a category is picked, Proveedor chips (managers), "Ver N productos" button, Limpiar.
- **Quick sheet:** ‹ 1 de 5 › · Ver todo / Ver menos · ×; name + price; tags; code · SKU · 17/mes; **Existencias por
  sucursal** ("normalmente 20 · 17/mes", this store highlighted, total); Precio · Costo · Margen (+ "Mx · última
  compra 19 nov"); Lotes; Actividad reciente; "Abrir producto completo"; bottom bar note + **Ajustar** / **Recibir en
  Oriente**.

What stays valid: the kit rules (`ProductRowLine`, `ProductRowFactsBuilder`, `ProductRowState`, `BranchStockLine`,
`ProductPager`, `OutsideChipNote`) were ported from the board's script. What was wrong: the UI on top of them. Row
lines on `ProductCard` / the chip bar are a stopgap, not the board.

**Fredy decided (2026-12-17): follow the board** — no Tarjetas / Lista toggle (supersedes `product-cards-epic.md`'s
layout switch) and no chip bar; **the row shows the product photo where the board draws the letter tile** (letter
tile only when there is no photo). Build order: (1) header + start screen + new row, (2) Filtros sheet on the ops
facets, (3) quick sheet.

## Step 0d result (farmacia-ops read 2026-12-17)

- `GET /products`: only `locationId, page, limit, search, exact, filter`. **No category / subcategory / attribute /
  supplier params** → filters (steps 6, 10) need an ops ask. `filter` values: outOfStock, lowStock, inStock, paused,
  lowMargin, outAlert, lowAlert, atRisk, expiring (90 days, expired included, one list), archived.
- Vencidos vs Por vencer: no server split, but `GET /inventory/aging/expiring` batches carry `quantity`, `unitCost`,
  `isExpired`, `daysUntilExpiry` → expired units, "$ a costo", soonest days and units are computed **app-side**.
- On the row's `stockAlert`: `zeroSince` (d en cero), `rate` (días de venta), `lastSoldAt` (d sin venta), `priority`
  (lost sales/day → "Venta perdida $X" = priority × days at zero, to verify), `pauseReason`. ✓
- **Missing: "normalmente tienes N"** (typical on-hand) for the Stock bajo context line → ops ask. Until then the line
  is "Quedan N · alcanza para ~D días" (the text Alertas already uses).
- Chip names on the board differ from the app: "Sin existencia" (app: Sin Stock), "Sin venta en 90 días" (En Riesgo),
  and a separate **Vencidos** chip the app doesn't have. Cashier rows show "Venta perdida $" (no cost) on Sin existencia.

## Ops contract (agreed 2026-12-17, farmacia-ops builds it; not in prod yet)

- `GET /products` + optional `categoryId` (includes subcategories), `subcategoryId`, `supplierId` (owner / manager /
  accountant; cashier 403 `SUPPLIER_FORBIDDEN`), repeatable `attr=Key:Value` (same key ORed, different keys ANDed).
  All ANDed with search / filter / location. Unknown ids → empty list.
- `GET /products/facets?locationId&search&filter&…` → `{ data: { categories: [{id,name,count,subcategories}],
  suppliers: [{id,name,count}], attributes: [{key, values: [{value,count}]}] } }`. Counts honor the *other* active
  facets, only count > 0; `suppliers` omitted for cashier. Matches the board's own counting.
- `StockAlert.typicalOnHand: number | null` → "Quedan N · normalmente tienes M".
- No `filter=expired`: Vencidos / Por vencer stay app-side.
- Kit side (step 6) starts when ops says it's testable locally.

## Gaps list

Filled by step 0c.

## Design's answers (2026-12-17, `tasks/ios-handoff.md`)

- Synced: Main, Precio, Proveedores, Lotes, Movimientos, Ajustar. Productos PNGs per estado × rol × tema (54) and the
  quick sheet at medium/large (4) are in `docs/design/boards/Productos/states/`. Re-render with `?regreso=ninguno`.
- Rail only on vencidos / sinstock (red) and porvencer / bajo (amber). Branch line past 2 stores: "store · otras N".
- "N más fuera de X" needs a search **and** an active chip.
- **The quick sheet does not replace the full detail**: the large detent has an "Abrir producto completo" link to Main. (D1 settled: build the sheet as drawn; the full detail stays.)
- Costo's pencil goes to **Movimientos**, not Editar. Main has no `rol`, so who sees it is ours to decide (D4).
- Name tags are hand-picked literals in the board, not derived from attributes: derive them ourselves (from `ProductInfo` / attributes) or skip.
- Stale price is a boolean in the sample data; the "6 months" rule is S2's task text, not drawn. FIFO margin = oldest lot's cost vs the headline's latest cost.

## Decisions for Fredy

- ~~**D1 — quick sheet or push?**~~ Settled by design: sheet as drawn, with "Abrir producto completo". Was: The board's Productos opens a half-height sheet (with ‹ › paging) and the full detail
  only on "Ver todo". Today a row pushes the full detail. Build the sheet as drawn (my default), or keep push and take
  only the row lines/filters? The sheet is the biggest piece (steps 4, 9).
- **D2 — scope order.** Default: list lines (1–3, 8) → detail gaps (7, 11) → quick sheet (4, 9) → filters (5, 6, 10),
  since the first two need no backend. Say if you want the sheet first.
- ~~D3~~ Done: design synced everything (0a).
- **D4 — Costo pencil (Fredy decided 2026-12-17): owner and manager** (the roles that see cost); it opens Movimientos. Cashier: no pencil.
  Confirm Costo is editable from the detail for owner only, or still only through receiving / "Corregir costo".

- **Vencidos (2026-12-18, app-side as ops advised):** `ProductFilter.expired` ("Vencidos", first in Filtros, critical dot) loads the server's `filter=expiring` list and keeps the products with an expired lot (`ExpiredProducts`, lots from /inventory/aging/expiring); the view pages through the whole list because it narrows on the phone. Kit tests green. Simulator: the Vencidos row (count 0 locally, no expired lots in the dev data), the pill and the empty state work; rows with a real expired lot not seen on screen. Ops only adds `filter=expired` if Fredy asks.
- **Attribute filters (2026-12-18):** `APIClient.request` takes `extraQueryItems` (repeated `attr=Key:Value`, which ops accepts: same key ORed, different keys ANDed); the list, the "N más fuera" count and the facets request send it. `FacetSelection.toggleAttribute/hasAttribute` (case-insensitive, tested). Filtros shows one chip row per attribute key with counts, the selection shows as a pill (and in the badge). Simulator as owner: Color → Negro 2 narrowed the categories, "Ver 2 productos", pill "Negro ×", 2 rows (Trackpad, Oso con playera). The old hint "Elige una categoría para filtrar por sus atributos" is stale (the server returns attributes without a category). Removed a stray `ProductsView.swift.bak` that `8739287` had committed.
- **Costo pencil (2026-12-18, D4: owner + manager):** `CostPencil.isVisible` (kit, 3 tests; written together with its code, so I never saw them fail) gates a pencil beside Costo in the detail's economics box; it pushes Movimientos (`activityFullView`) through a `navigationDestination`. Simulator as owner: pencil shows next to Costo on Paracetamol, tap opens Movimientos (Todos / Recepciones / Ajustes). Cashier / accountant hiding is the tested rule, not seen on screen. Detail gaps still open: tags under the name, "~2/día · cubre 12 d", Traspasar, FIFO margin line, stale-price warning, expiry notice, Nombre en ticket/Square, Más acciones.
- **Detail tags + pace line (2026-12-18):** the detail's name block now shows the base name with the tag chips (shared `Product.rowTags` + `ProductTagChips`, replacing three copies in the row, the quick sheet and the detail) and, under the codes, `StockPace` ("~2/día · cubre 12 d", "vendía ~3/día" at zero, one decimal under 1/día; kit, tests). Simulator: the detail still opens fine, but the dev products I opened (Tesalon, Paracetamol) have neither tags nor a sales rate, so the new lines were not seen on screen. **Tesalon mismatch resolved:** the Recientes row showed 8 until the detail refreshed it, then 18 — the row came from a stale cached copy, not a wrong figure in the sheet.
- **FIFO margin line (2026-12-19):** `NextLotMargin.make` (kit, 4 tests, seen fail first) gives the margin at the lot that leaves next when its cost differs from the shown cost; the economics box prints "Con el lote que sale ahora: 28.5% · $57.04 por unidad" under Margen (owner/manager/accountant, whoever loads the lots). Simulator as owner on Tesalon: cost $140.89, next lot $142.96, price $200 → 28.5% · $57.04, matches. **Traspasar skipped by Fredy's call** (the board puts it on another store's row, but the app only sends from the current store); left for later. Still open in the detail: stale-price warning (rule unconfirmed: the board's `rose && pct < lowMarginPct`, "El costo subió con la compra del …"), expiry notice with Ver lotes, Nombre en ticket/Square, Más acciones.
- **Cost-rose warning (2026-12-19):** `CostRiseWarning.isActive` (kit, 5 tests, seen fail first): the shown supplier's last purchase cost more than the one before AND the margin is under the low-margin threshold; the economics box prints "El costo subió con la compra del 16 dic · margen bajo (menos de 20%)" in amber. **Threshold is the 20% default**: the store's `lowMarginPct` lives in `GET /inventory/stock-alert-settings`, which refuses anyone but the owner, so the app doesn't read it yet (the rule already takes it as a parameter). Not seen on screen (the dev data has no product with a raised cost and a thin margin); the detail still builds and the rule is covered by tests. The board's "stale price (unchanged 6+ months)" reading was dropped: the board's own code only has the cost-rose rule.
- **Expiry notice (2026-12-19):** `ExpiryNotice.make` (kit, 4 tests, seen fail first): lots with stock and an expiry; expired lots (daysUntil <= 0, as `Expiry.tone`) win, else those within 30 days ("este mes" in the board); units and cost are summed over that group, the date is the earliest. The detail shows a tinted banner above the economics ("caducan 3 uds · $169.29 a costo · al cierre del 1 ene 2027" / "5 uds no vendibles · … venció al cierre del …") with **Ver lotes** scrolling to the Lotes section (`ScrollViewReader`). Cost only with `canViewCosts`; the lots load for owner/manager only, so a cashier sees no banner. Simulator as owner: Betametasona (Por vencer list) shows the banner (3 × $56.43 = $169.29 ✓) and Ver lotes scrolls to the lot. Expired variant not seen on screen (no expired lots in the dev data). The board's primary action under the notice (Promoción / Registrar merma) is not built. Still open in the detail: Nombre en ticket/Square, Más acciones.
- **Promoción (2026-12-19, Fredy: "lower the price"):** no promotion exists in the app, API or schema, so the expiry banner's **Promoción** button (only while the lot is still sellable, for who may edit the price, and only when a price can be suggested) opens Editar precio on `PromotionPrice.suggested`: 10% off, rounded down to a whole peso, never below the cost (kit, 4 tests, seen fail first). The price travels in the sheet item (`DetailSheet.editPrice(suggested:)`); a first try with separate `@State` did not reach the sheet (field stayed empty), caught on the simulator. Simulator as owner on Betametasona: $90 → field starts on 81, "Cambio de precio −$9.00", "Nuevo margen 30.3%", Guardar enabled. **Not saved** (it would write the price to every store and Square). The new price covers the whole product and nothing restores it; a real promotion (percent + end date + Square) would need ops. Registrar merma for expired lots (the board's other button) is not built; Ajustar → Vencido already exists.
- **Registrar merma (2026-12-19):** the expiry banner's one action follows the board: Promoción while the lot is still sellable, **Registrar merma** once it expired (opens the existing Ajustar → Vencido form, `.adjust(.expired)`). One-line switch on `ExpiryNotice.tone`, no new rule. Seen on screen as owner: the banner with Promoción + Ver lotes fits at iPhone 17 width (the subtitle wraps to two lines); the expired variant (Registrar merma) was not seen, the dev data has no expired lots. Still open in the detail: "Más acciones" sheet, "Nombre en ticket/Square".
- **Más acciones (2026-12-19) — not built, on purpose:** in the board the "⋯ Más acciones" sheet only replaces Ajustar in the bottom bar when the product has an expiry badge. Its rows are Traspasar (skipped by Fredy), Registrar merma (the Ajustar menu already has Vencido, and the banner has the button once a lot expired), Recibir inventario and Ajustar (both already in the bar). Nothing would be new, so the bar keeps Ajustar (menu) + Recibir. Reopen it if Traspasar or a real Promoción come back. Still open in the detail: "Nombre en ticket/Square".
- **Nombre en ticket y Square (2026-12-19):** Detalles shows the whole product name (what the ticket and Square print) under Categoría, only when the header splits the name into base name + chips (`product.rowTags != nil`), as in the board. Seen on screen as owner on Trackpad: header "Trackpad" + "1 pz", Detalles "Nombre en ticket y Square · Trackpad Apple c/1". With this, the detail gaps from the board's text are all closed or decided: Costo pencil ✅, tags ✅, "~N/día · cubre" ✅, FIFO margin ✅, cost-rose warning ✅ (20% default threshold), expiry banner + Promoción / Registrar merma ✅, Nombre en ticket ✅; Traspasar skipped (Fredy), Más acciones not needed.
- **Cleanup (2026-12-19):** deleted `ProductCard.swift` (unused since the board rebuild, with its pbxproj entries). `ProductRow.swift` stays: Alertas' `StockAlertProductsView` still uses it.
- **Restyle to the canvas look (2026-12-19, Fredy: Productos felt unlike Nuevo producto / Recibir):** section captions ("Recientes", "Explorar por categoría") use `SectionHeader` (cap label + hairline rule, as in the forms and the board's `.sechead`); product names `.subheadline` semibold (board 14px/600, was `.headline`), price `.headline` (was `.title3`). Seen on screen as owner. Not changed: the rows still sit in one `List` card without the 0.5 pt hairline border the forms' cards have (the board also draws the rows in one card), and the large "Productos" title stays.
- **Row type + costo (2026-12-19, Fredy compared a board screenshot):** numbers use a monospaced face like the board's `.num` (price `.callout` mono semibold, costo / barcode `.caption` mono) instead of `monospacedDigit` on the system face. The start screen's Recientes had no "costo $X" because the cache keeps no cost (role-dependent, by design): for roles that see costs `ProductsViewModel.addCosts` fetches the ≤8 recents (`GET /products/:id`) and keeps the copies in `recentsWithCost`, which every `refreshRecents()` prefers over the cached one. Seen on screen as owner. Open: on a longer row the monospaced barcode + "· Lolita 18 uds" line truncates ("75010650…"); the board fits it.
- **Row scale + no store name (2026-12-19, Fredy):** details / barcode / costo / unit `.caption2` (board 11 px), price `.footnote` mono (board 13 px), name stays `.subheadline` semibold (15 pt vs 14 px). The store name is gone from the row's stock text ("· 18 uds", "1 ud"): the store switcher at the top says where you are; `ProductBoardRow.storeName` removed. This also fixed the barcode line truncating. Quick sheet / Filtros / detail not touched.
- **Stock under costo (2026-12-19, Fredy):** the units ("3 uds", tone-colored when low) moved from the left detail line to the right column under costo, shown when no state is chosen (with a state the headline already carries it). The left line is now just the barcode. Seen on screen as owner.
- **Text size setting (2026-12-19, Fredy: go back to the previous sizes, or a setting):** Ajustes has "Filas compactas en Productos" (`@AppStorage("compactProductRows")`, off by default). Off = the earlier row sizes (details / barcode / costo `.caption`, price `.callout`); on = the board's scale (`.caption2` / `.footnote`). Names stay `.subheadline`, stock stays under costo, no store name, in both. Per phone, not per account. Seen on screen as owner, both modes. Quick sheet / Filtros / detail don't follow it.
- **Quick sheet height, dim, switch (2026-12-19, Fredy):** (1) the sheet rests at `PresentationDetent.quickOpen` = 62% of the screen (was `.medium`, ~50%), still `.large` on "Ver todo"; (2) a 14% black overlay (no hit testing) dims the list behind while the sheet is at its resting height; the system dim already applies at large; (3) "Filas compactas" now also applies to the quick sheet and the product detail: `compactProductText()` lowers Dynamic Type two steps there (the user's own size still counts, so accessibility sizes aren't capped). Seen on screen as owner: sheet, dim and smaller text. Not seen: the detail with the switch on; the sheet at the largest text size with the taller resting height.
- **Quick sheet → full product (2026-12-19, Fredy):** the dim is 22% (was 14%); the "Los movimientos se registran en …" note above Ajustar / Recibir is gone; **Ver todo opens the full product**, and pulling the sheet up to its large height does too (`openFullOnExpand`, the sheet snaps back to its resting height). Seen on screen as owner: Ver todo and the drag-up both land on the full detail. The large-height content (Lotes, Actividad, "Abrir producto completo") in `ProductQuickSheet` is now unreachable; delete it when Fredy confirms he doesn't want the in-between height back.
- **Pull-up blocked (2026-12-19, Fredy: the snap-back then full view felt jerky):** the quick sheet has one detent (`.quickOpen`), so pulling it up does nothing; **Ver todo** is the only way to the full product. Seen on screen: a drag-up leaves the sheet where it was. Open: `ProductQuickSheet`'s `detent == .large` branches (Lotes, Actividad, "Abrir producto completo") are now dead code; delete them in a cleanup.
- **Quick sheet title (2026-12-19, Fredy):** the price next to the name is gone (it is in the row you tapped and in the Precio / Costo / Margen card), so the name takes the full width. Built, not seen on screen.
- **Quick sheet button, search focus (2026-12-19, Fredy):** (1) Ajustar is a white card with the hairline (it was `line2` on the sheet's paper, nearly invisible); (2) the first keystroke no longer drops the keyboard: the field lives in two different lists (start screen / results) and the swap rebuilt it, so `ProductsView` holds a `@FocusState` and refocuses when the text goes empty ↔ non-empty; (3) opening a product sheet clears that focus so the keyboard doesn't cover it. Seen in the simulator as owner: typing "Tes" kept the cursor in the field through the swap, and the sheet opened with the cursor gone and Ajustar visible. The simulator showed no software keyboard (hardware keyboard attached), so the keyboard itself is to be confirmed on the phone.
- **Search keeps the keyboard (2026-12-19, Fredy; supersedes the "pinned" note):** the first character of a search still dropped the keyboard on the phone. Reproduced in the simulator with the on-screen keyboard (hardware keyboard off) and found with a temporary log: the search bar disappeared and came back ~460 ms later. Cause: `viewModel.isCatalog` is `load.query?.isCatalog ?? true`, so on the first character the view model still held the start screen's empty catalog and the body took its whole-screen "Cargando productos…" branch, replacing the List (field and keyboard with it) until the results arrived. The loading and empty branches now also require the *screen's* query to be the catalog (`listLoadKey.query?.isCatalog == true`), so only "Ver todo" gets them. Also: one `mainList` (sections change inside a single List instead of swapping `homeList` / `productsList`), with `mainList` in a single branch of the `if`; the field is back in the list header (not pinned, scrolls with the list); the refocus workaround is gone. Checked in the simulator: after typing "t" the keyboard and its suggestions stay. Not tried on the phone yet.
- **Clear (X) opened Filtros (2026-12-20, Fredy):** with the search bar back in the List header, its two Buttons (clear ×, Filtros) shared one row, and an unstyled Button in a List row fires together with its neighbours. Both now `.buttonStyle(.plain)`. Built, **not yet checked on screen**: the local Postgres (`localhost:5432`, `farmacia_db`) was down, so the API answered every login with a Prisma `findUnique` error.
- **Detail restyle to the canvas look (2026-12-21, Fredy):** `card()` is now the white hairline card (detail, lot sheet, suppliers sheet), section titles use `CardHeader` (cap label + rule), paper background, ink bottom bar, and price / cost / margin moved to their own card below inventory, as on `Main`. Styling only. Seen on the simulator as owner (top of the detail); the lot and suppliers sheets not seen. Ops built `PATCH /inventory/lots/:batchId` for the boards' Agregar / Editar caducidad (their branch `feature/lot-expiry-edit`, local only, not committed); app side not built.
- **Lot expiry edit (2026-12-21, Fredy):** `LotExpiryRequest` (kit, 3 tests; written with the code, not seen failing) sends `null` to clear and nothing when the month is unchanged (keeps the stored day); `LotExpirySheet` from the lot row; the lot sheet reads the new top-level `expiryDate`. Simulator as owner against local ops: cleared a lot's date, the row and banner updated, DB held NULL; date restored afterwards by SQL. Not seen: setting a month from the wheels, manager, the lot sheet. **Ship order:** ops (`feature/lot-expiry-edit`, uncommitted when built) must deploy before this app build, or the lot sheet shows no expiry and saving fails.
- **Sync dock + Recientes (2026-12-22, Fredy):** the board's four catalog sync states (`CatalogSyncStatus`, kit) replace the warm-up bar; the "X de Y sincronizados con Square" line is gone. `RecentFill` fetches recents the cache lacks via `GET /products/:id` (no ops change). Not seen on screen: offline, failed, download progress. Open: offline also shows the app-wide "Sin conexión" banner.
- **Detail to the board (2026-12-22, Fredy, screenshots):** store-named Inventario/Actividad cards with AQUÍ and Ver todo (the Movimientos link moved there), Precio/Costo headers with pencils, "N proveedores · ver precios", lots that expand (`LotPanel`, `LotFlow`) with caducidad / Corregir costo (purchases) / Merma (next-out lot only, FIFO) / Ver detalle, "En <tienda>" over the action bar. Removed the risk badge, aging bar and >90 d cash line (`ProductAlert`, `BarSegments` deleted). Left out: Traspasar (skipped earlier). The price header shows the product's own currency (local data says USD; board says MXN).
- **Editar precio to the board (2026-12-22):** board `Precio` layout; `PriceGuard` (kit: below cost, or ≥3× / ≤⅓ of the current price; warns only), margin chips 25/30/35, costo vigente with its date. Kept until design answers: the store / Square toggles and decimal typing. Left out (no price history): the "antes" chip and "Mismo precio desde". Sent design five questions; no answer yet.
- **Editar precio, Fredy (2026-12-22):** margin chips removed; the new price uses `BoardMoneyField` (cents from the right, as Nuevo producto). This settles design question 5; question 2 no longer applies here.
- **00 key (2026-12-22):** money fields show a **00** button in the keyboard bar (`CentsEntry.doubleZero`, tested). Not seen on screen: the simulator keyboard did not appear and simulated typing did not register; check on device.
- **Lots collapsed (2026-12-22, Fredy):** every lot starts closed, including SALE SIGUIENTE (the board opens it).
- **Ajustar inventario (2026-12-22):** one sheet per board `Ajustar` (rules in `AdjustSheet`); Ajustar opens it directly in the detail and quick sheet; Pausar/Reanudar moved to the bottom of the detail. "Otro" sends `OTHER` with a negative quantity (note required); "Baja" (`WRITE_OFF`) and the free "Razón" field are gone from the app. Contar keeps opening count, lots, cost, counted-by. "Vencidas · N" only from the detail (it has the lots). Seen: Sacar and Contar as owner; not seen: Agregar, Otro, warnings, lot rows, opening count; nothing was saved. Sent `design` 7 logic questions, no reply yet.
- **Detail status signals (2026-12-22):** from the board: stock 0 in red, sales line amber when stock and no sale >30 d (`StaleStock`), lot ▲/▼ cost delta (`LotCostDelta`). Kept Fredy's decisions (lots collapsed, no Traspasar, no Más acciones, Ajustar one sheet). Open for Fredy: margin colors (app: red under 10%; board: amber under 20% only). Sent `design` the status/colors/logic questions.
- **`design` answered (2026-12-22, ios-handoff.md):** statuses stack in separate cards (only warn beats stale in the price card); 20% low margin confirmed; "este mes" is a board flag (app keeps 30 days); Sacar over stock blocks, "Otro" saved as Otro, count diff warns only; board has no per-lot count, offline or Agregar cost. Added from the state screenshots: Agotado badge (header and other stores), "N vendibles" when lots are expired. Open for Fredy: margin red under 10% (board: amber only); Editar precio's two toggles (board: none).
- **Decided (2026-12-23, Fredy):** Editar precio has no switches: a price always goes to Square, and to every store when the owner saves (a manager can only change their own; the API refuses more). Margin stays red under 10%, unlike the board.
- **No-results card (2026-12-23):** built per `design` (ios-handoff.md 2026-12-23). As on the board, Quitar filtros also clears the search, and Dar de alta opens an empty form. Decided (Fredy): the form stays empty, no carry-over of the search. Not on the board, not built: suggestions, archived matches, other stores.
- ✅ **Editar producto's price has no switches either (2026-12-23, Fredy):** same rule as Editar precio; the "Square POS sigue mostrando el precio anterior" note went with them.
- **Review (2026-12-23):** `reviewer` approved `48fc3af`; its two suggestions are in (the cache keeps its container; a view model with no store loaded doesn't write to the cache). Lot expiry picker checked against the server's limits: it offers last year to 10 years ahead, the server takes 2000 to 15 years ahead.
- **Pull to refresh in the detail (2026-12-24, Fredy's iPhone: an empty space stayed under the bar):** the screen re-rendered during the refresh and cancelled it halfway, which also blanked the other stores' stock. It now runs in its own task, and an empty stock answer keeps the rows on screen. Seen on the simulator: before, the Oriente row vanished after a pull; after, it stays and the spinner's space closes. The stuck space itself never reproduced on the simulator; Fredy checked it on the iPhone: fixed.
- **Names and tags for medicines (2026-12-24, board Main `PARTS`):** the board splits a name into title + tags only when it was built from the captured fields; migrated products keep their full name. `ProductRowTags` now does that for a medicine whose name is the server's generated one: ingredients joined with " + ", one dose tag in the same order, the form when the package doesn't say it, the package. A migrated or typed name stays whole on purpose: it carries the brand and the count, which the definition lacks (1,239 of 1,242 local medicines have no presentation), and some links are wrong ("Loratadina ambroxol tableta" is linked to a 500 mg capsule). The detail shows the laboratory before the codes, also on whole names (the board only on split ones). Seen on screen: the laboratory line. Not seen: a split medicine (no local product has a generated name).
  - [ ] List row and quick sheet: they show the tags as soon as the server sends `medicationDefinition` and `generatedName` in the list and sync (ops main ef2235a, with a migration; ops was deploying it to production on 2026-12-24, success not confirmed yet). App side done on `feature/list-medicine-tags`: the saved catalog keeps the tag fields (`CachedProduct.rowTagsData`, only for names that split); rows saved before it get them with the next change or the weekly full download. Checked: an existing simulator catalog opened with its rows and cursor; save and reload in the throwaway package. A price edit's reply lacks the definition, so it no longer clears the saved tags (reviewer's finding). To do when the server has it: see a split row, and the same row offline.
- **Pull to refresh, every screen (2026-12-24):** measured with a temporary log, the pull's task was cancelled on Inicio and Alertas too; on Alertas "Productos por Vencer" and "Acción Requerida" vanished after a pull. All 15 screens now use one `pullToRefresh` (Core/DesignSystem/PullToRefresh.swift), which finishes the work in its own task. Seen on the simulator: Alertas keeps its cards. The other screens share the modifier and weren't pulled one by one. `scripts/add-swift-file.py` now also accepts the project's 16-character ids.
  - Since a pull now outlives its screen, Nómina's session cache takes only answers asked for in the same session (`NominaCache.storeTeam/store(session:)`), so one person's payroll can't land in the next login (reviewer's finding).
