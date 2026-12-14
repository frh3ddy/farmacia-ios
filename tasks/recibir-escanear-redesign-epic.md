# Recibir + Escanear redesign epic

**Branch**: `feature/editar-medication-link` for now (move to `feature/recibir-escanear-style` before committing).
**Boards**: `docs/design/boards/Recibir`, `docs/design/boards/Escanear` (design confirmed 2026-12-11: shape final, not pixel-checked against the app).

## Recibir inventario (ReceiveInventoryFormView)
- ✅ Style pass 1 (uncommitted): section headers are `SectionHeader` (caps + hairline); Notas is "Notas · opcional"; bottom bar uses `ink: true`. Checked on the simulator (light).
- ✅ Form → ScrollView + cards (uncommitted): product card, quantity card, Proveedor y costo card (Proveedor / Factura · opcional / Costo unitario cells + Última compra chip), price card, Lote card (capture button, Caducidad | Lote side by side via `MonthYearPicker(boardStyle:)`, stacked at accessibility sizes), Notas card; footers are captions under their card. All fields keep `.formField`/`.id`, same `focusOrder`. Sim-checked layout; NOT checked: Next/Done order and scroll-to-field with the keyboard (the sim hides it), dark mode, largest Dynamic Type, a failed-save shake. Do these on the iPhone.
- ✅ Cajas removed (uncommitted): view state/fields, `PackQuantity` + tests, `ReceivingDraft.boxes/perBox` + 2 tests. kit tests 1740 pass, app builds. Simulator check pending.
- ✅ Quantity card (uncommitted): quick adds +1/+5/+10/+20 (`BoardChip`, add to what's typed), per-store rows inside the card, this store first in ink, others muted (`StoreStock.rows`, tested; replaces `StoreStock.summary`). Simulator-checked.
- ✅ "Última compra" chip (uncommitted): `ReceivingCost.lastPurchase` ("$16.50 · Nadro · 19 nov"; replaces the "Anterior" hint), `PreviousCost.receivedAt` from the newest receiving. Tested. Gap: when the previous cost is the selected supplier's own last cost (the usual case) it has no date or name yet, so the chip reads just "$20.00".
- ✅ Price card (uncommitted): big price ("Precio nuevo" once changed) with its margin, "Otro precio ›" (whole row tappable) replaces the "Cambiar precio" switch, "Antes $x · Deshacer", margin chips + "O escribe uno". Same state (`updateSellingPrice`), so the submit path is unchanged. Sim-checked.
- 🔕 Factura hidden (Fredy, 2026-12-11: "we don't really enter a Factura"): `ReceiveInventoryFormView.showsInvoice = false` hides the cell and its focus slot; the field, draft and request still carry `invoiceNumber` (empty). To bring it back: flip the flag (the board still shows "Factura · opcional"; design to keep or drop it).
- ✅ Lote y caducidad: see the cards conversion above. `ExpiryPlacement` no longer orders rows (the board puts Caducidad left, Lote right); it only drives the "Vacío si no tiene caducidad." footnote now. Decide whether to drop the type.
- ✅ Price card trap (reviewer): "Deshacer" shows whenever "Otro precio" is on, even with no cost/price yet; whole row tappable. `SectionHeader` gives its label layout priority so long titles don't wrap beside the rule.
- ✅ Reviewer money-safety fix: `CentsEntry.init(value:)` now caps at $99,999.99 (was cutting $150,000.00 to $15,000.00 through a margin chip); test added.
- ✅ "Mantener el margen de 60% · $75.00" (Fredy 2026-12-14): when the cost went up and the product had a margin at the old cost, the price card shows a one-tap button that opens the price and fills it with `ReceivingPrice.keepingMargin` (the same path as the "antes" chip). The kept price is rounded UP to a whole peso (`ReceivingPrice.keepingMargin`, Fredy 2026-12-14: $27.12 → $28; test first); `PriceSuggestion` (the 30/40/50% chips in Nuevo producto, Recibir and the price editor, and the kept margin) now rounds up to a whole peso everywhere (Fredy: yes, all screens). Sim-checked: cost up → button shows with the kept price; margin unchanged. View-only, no kit change.
- ✅ iPhone feedback 2026-12-14 (Fredy): selected margin chip text was unreadable in dark mode (white on the light tint) → now the page colour (`Color.ds.paper`); "Otro" chip removed in Recibir (`MarginChips(showsOther: false)`; Nuevo producto and the price editor keep it) so the "60% · antes" chip is as wide as its text; the location strip is gone from Recibir (the "Entra a {tienda}" pill still names the store); Recibir opens full screen from the product detail (`fullScreenCover`, like Editar) instead of a sheet. Sim-checked in dark mode. The scan flow's inline Recibir is unchanged.
- ✅ Cost-change line shows the peso difference (Fredy 2026-12-14): "▲ $3.39 (9%) vs último $36.61" (`CostChange.difference`, tests first).
- ✅ Cost block: a card cell (cap label, big `$ 20.00`, ⊗, "Última compra" chip). Cost and the "O escribe uno" price use `BoardMoneyField` (cents entry, as Nuevo producto; Fredy 2026-12-11). Sim-checked with real key presses: 1,1,2,2 → $11.22, margin and "▼ 44% vs último" follow. `AmountField` is no longer used here.
- ✅ Bottom bar (uncommitted): `ReceivingForm.actionTitle` ("Indica la cantidad" → "Recibir {n} ud(s)", tested), `isReady: issues.isEmpty` (dimmed, still takes the tap), "Entra a {tienda}" pill via `PrimaryActionBar.destination`. Simulator: label, pill, "Indica cuántas recibiste" + "Falta cantidad" on tap, section order checked.
- ⬜ Check the "Ya se recibieron…" note's "Ver" link on a product received today/yesterday.
- Design answers (2026-12-11, board updated + full PNGs `Recibir-{piedra,noche}-full.png`):
  - Order: OVERRIDDEN by Fredy ("follow the board order for everything"): Cantidad → Proveedor y costo → Precio → Lote y caducidad → Notas. ✅ app done (uncommitted); `ExpiryPlacement` now only orders the rows inside the lot section. Design asked to restore that order in the board.
  - ~~Cajas toggle stays~~ OVERRIDDEN by Fredy: the board had no Cajas on purpose; follow the board. Design asked to revert their Cajas additions.
  - Per-store stock rows: current store live/bold, others dimmed; no role gating on this screen (Escanear gates Recibir to encargado/dueño).
  - Bottom bar: label "Indica la cantidad" until units > 0, then "Recibir {n} ud(s)" (not "Recibir en {tienda}"); location pill "Entra a {tienda}" above it.
  - Factura stays: "Factura · opcional" row under Proveedor, above Costo unitario.

## Escanear (ScanFlowSheet)
- ⬜ Board: full-screen camera + floating controls; one sheet small → medium → full; modes Consultar/Recibir/Contar; session chips ("Recibiendo en {tienda} · de {proveedor}"); "¿De quién recibes?" gate on the camera; session summary; mode-switch alert with an open session; toast with undo. Cajero: Consultar only, no cost.
- ⬜ `ScanSession` in FarmaciaKit (items, units, spend, mode-switch rule), test first.
- ⬜ Undo of a receiving: decide delete vs reversing entry (needs farmacia-ops if delete).
- Device run of the Vision scanner still pending (barcode-scanner-epic).
