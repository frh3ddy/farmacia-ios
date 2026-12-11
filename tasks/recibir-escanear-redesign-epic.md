# Recibir + Escanear redesign epic

**Branch**: `feature/editar-medication-link` for now (move to `feature/recibir-escanear-style` before committing).
**Boards**: `docs/design/boards/Recibir`, `docs/design/boards/Escanear` (design confirmed 2026-12-11: shape final, not pixel-checked against the app).

## Recibir inventario (ReceiveInventoryFormView)
- ✅ Style pass 1 (uncommitted): section headers are `SectionHeader` (caps + hairline); Notas is "Notas · opcional"; bottom bar uses `ink: true`. Checked on the simulator (light).
- ⬜ Form → ScrollView + cards (as Editar). Risk: keyboard focus (`formField`, `formKeyboard`), field hit-testing. Do after design answers.
- ✅ Cajas removed (uncommitted): view state/fields, `PackQuantity` + tests, `ReceivingDraft.boxes/perBox` + 2 tests. kit tests 1740 pass, app builds. Simulator check pending.
- ✅ Quantity card (uncommitted): quick adds +1/+5/+10/+20 (`BoardChip`, add to what's typed), per-store rows inside the card, this store first in ink, others muted (`StoreStock.rows`, tested; replaces `StoreStock.summary`). Simulator-checked.
- ✅ "Última compra" chip (uncommitted): `ReceivingCost.lastPurchase` ("$16.50 · Nadro · 19 nov"; replaces the "Anterior" hint), `PreviousCost.receivedAt` from the newest receiving. Tested. Gap: when the previous cost is the selected supplier's own last cost (the usual case) it has no date or name yet, so the chip reads just "$20.00".
- ✅ Price card (uncommitted): big price ("Precio nuevo" once changed) with its margin, "Otro precio ›" (whole row tappable) replaces the "Cambiar precio" switch, "Antes $x · Deshacer", margin chips + "O escribe uno". Same state (`updateSellingPrice`), so the submit path is unchanged. Sim-checked.
- 🟡 Lote y caducidad (uncommitted): header "· opcional", board's "Capturar caducidad y lote con la cámara" row on top (replaces the small camera icon in the Lote row; hidden when the scanner isn't supported, so not visible on the simulator: check on the iPhone). Still open: Caducidad | Lote side by side (needs the card layout, the month picker expands inline) and Notas as its own card.
- ✅ Price card trap (reviewer): "Deshacer" shows whenever "Otro precio" is on, even with no cost/price yet; whole row tappable. `SectionHeader` gives its label layout priority so long titles don't wrap beside the rule.
- ⬜ Cost block: big cost with clear button; supplier / Factura labels stacked over their values (with the form → cards conversion).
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
