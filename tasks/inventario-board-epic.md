# Inventario epic (boards `Inventario` S13, `Traspasar` S14, `ParaTraspasar` S15, `EnCamino` S16, `AbrirCaja` S17, `Sueltos` S18)

Fredy, 2026-12-24: the Inventario tab from its board, and every screen it depends on. Tests first.

## Today
| Board | App |
| --- | --- |
| Inventario | `InventoryHubView`: a plain list (Recibir, Contar, Transferencias, Movimientos, Sueltos, Conteo inicial) |
| Traspasar | `TransfersView` + `TransferProductSheet`, rules in `TransferDraft` (saved list, stock refresh, safe resend) |
| ParaTraspasar | nothing; the API has `GET /transfers/suggestions` |
| EnCamino | `ShipmentReceiveView`, a sheet from Transferencias › Por recibir |
| AbrirCaja | nothing on this tab; the API has manual opening and `GET /inventory/break-bulk/automatic` |
| Sueltos | `SueltosView` |
| Conteo inicial | `OpeningCountSection` (start, not counted, end) |

The API already serves everything the boards need, as far as read (2026-12-24, ops `feature/receiving-cost-preview`).

## Steps
1. [x] Rules for suggestions (`TransferSuggestion`): facts, expiry notes, edited quantity, totals.
2. [x] Para traspasar (`TransferPicks`, `TransferSuggestionsView`): choose, edit, add to the saved list. Opens from Transferencias. The list has no photos: the suggestions don't bring them.
3. [x] Traspasar (`TransfersView`) to the board, keeping `TransferDraft`'s rules, the quantity sheet and Recientes (the "may have been sent" warning points there; the board has a clock instead). − at 1 removes a product. Expiry notes show only on suggested products: no other call brings lot dates.
4. [x] En camino (`ShipmentReceiveView`): count what arrived, missing units, lot dates, Square retry for the owner. Opens from Traspasar › Por recibir until step 6. Lot dates need OPS's `sourceInventory` (local only, 2026-12-24); without it they're hidden. Not tried: a real receive, the confirmation, a Square failure.
5. [ ] Abrir caja and Sueltos to their boards.
   - [x] Abrir caja (`OpenBoxView`, `BoxOpening`): boxes with a suelto, search or scan, preview, openings by sales. Boxes leave oldest received first, so the first lot comes from the valuation report (`inventoryLots` skips undated lots). A repeat sends the same `clientRequestId`; OPS has it local only (2026-12-24) and production ignores it, so after a timeout the count locks and the screen says to check Movimientos first. Unlinked boxes show only when searched: no call lists them. Not tried: a real opening, an expired first box, a Square failure.
   - [ ] Sueltos to its board.
6. [ ] The tab: tiles, Pendiente, Hoy, Movimientos recientes (`StoreMovements`).
7. [ ] Conteo inicial from Pendiente.

## Kept over the boards (Fredy)
- The app's text sizes. The store shows once per screen. Owner and manager only.

## Design's answers (2026-12-24)
- Ajustar o merma has no product step on the board: scan or search first.
- Counting is inside Ajustar and in the scanner, with no tile of its own. Conteo inicial opens the scanner.
- Hoy: only receivings and write-offs are defined. A day with nothing isn't drawn.
- Movimientos recientes: 3 rows, all open the store's Movimientos.
- Boxes opened by sales go in Abrir caja ("Abiertas por ventas · últimos 7 días"). Sueltos opens only from there.
- Not drawn: empty Pendiente, more than two stores, several shipments, loading and failures, half-counted shipments.
  Ours: a row shows only with something to do, one row per store or shipment, and the app's usual loading and failure.
- Square failure in En camino says "Reintenta en la web"; the app can retry for the owner, as in Movimientos.

## For Fredy
- [ ] Keep the Contar button (the board drops it)?
- [ ] Sueltos moves under Abrir caja?
- [ ] Does a manager see Conteo inicial while it's in progress?
- [ ] Retry Square in the app for the owner, instead of "en la web"?
- [ ] What Hoy counts as "Entraron" (receivings only, or also received transfers).
