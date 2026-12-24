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
5. [x] Abrir caja and Sueltos to their boards.
   - [x] Abrir caja (`OpenBoxView`, `BoxOpening`): boxes with a suelto, search or scan, preview, openings by sales. Boxes leave oldest received first, so the first lot comes from the valuation report (`inventoryLots` skips undated lots). A repeat sends the same `clientRequestId`; OPS has it local only (2026-12-24) and production ignores it, so after a timeout the count locks and the screen says to check Movimientos first. Unlinked boxes show only when searched: no call lists them. Not tried: a real opening, an expired first box, a Square failure.
   - [x] Sueltos (`SueltosView`, `LooseLinkSheet`, `LooseLinkEdit`): the store's links with search; a sheet links, edits or unlinks. Opens from Abrir caja ("Vínculos"), no longer from the tab. Changing piezas por caja warns that it applies in every store; a suelto that opens back into the box can't be saved. Left out: the board's list of boxes without a suelto and its "Sugerido" (no call lists them; the search does both jobs). Not tried: a real link or unlink.
6. [x] The tab (`InventoryHubView`, `InventoryToday`, `PendingInventory`): Recibir across the top, then Contar, Ajustar o merma, Traspasar and Abrir caja. Pendiente has shipments to receive, Para traspasar and Conteo inicial. Ajustar o merma picks the product first (`AdjustPickerView`).
   - Para traspasar opens Traspasar, not the suggestions: what's chosen there goes into its list.
   - Hoy leaves out boxes opened, sale covers and Conteo inicial; it hides on a day with nothing, or when a load failed. Recientes covers 7 days.
   - Not seen: a shipment in Pendiente, a manager's tab, a real adjustment from the picker.
7. [x] Conteo inicial (`OpeningCountView`) opens from Pendiente; the owner starts, counts and ends there. A manager's row shows while one is open and goes straight to the scanner. "De N productos" isn't shown: the server sends only what's counted. Not tried: a count in progress on the new screen.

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

## Fredy decided (2026-12-24)
- Traspasar has no location strip; the board's "Sale de {store}" line names the store instead.
- Keep the Contar button.
- Sueltos opens from Abrir caja only.
- A manager sees Conteo inicial while it's in progress.
- The owner retries Square in the app.
- Hoy's "Entraron" counts receivings and received transfers.

## Review of 829ac1d (2026-12-24)
- Opening a box is sent once (`RetryPolicy.attempts`): the app's automatic retry on a 5xx could open another. An opening is saved on the device before it's sent (`PendingBoxOpening`, by store and box); with no clear answer the screen asks whether it opened before it can be sent again, as the same opening.
- What's left until OPS deploys the replay: answering "No se abrió" when it did opens another box, and another phone doesn't know about the first try.
- Para traspasar starts from the quantities already in the list. En camino says when a receipt may be saved. −/+ can be held.
- After the approval of d83a4f8: the unanswered box goes first in the list, even with none left, and the question says when it was sent; a refresh in flight can't replace an opening being sent; the boxes opened come from the server's adjustment.

## States of Traspasar and Abrir caja (2026-12-24)
- [x] Traspasar: "Traspaso a X" heading, result card (sent, on its way, refused, no answer), search results with what a tap does,
  "Revisa caducidades", lines that can't go, confirmation sheet.
- [x] Abrir caja: result card on the list, Square failure under it, and the expired box's date.
- What stays after a send is what the server's shipment doesn't have: a retry returns the first shipment.
- Not as the board: a result opens the quantity sheet (the board adds 1); the notes go above the products in the confirmation.
- Design: the boards have no loading, failure, no answer, or third store; those are ours.
- [x] Expiry of every listed product (`POST /transfers/positions`, `TransferPosition`); it wins over the suggestions, which are older.
- [x] The server refuses a send with expired units (409 `EXPIRED_STOCK`; Fredy, 2026-12-24). The app leaves out what it knows is expired;
  a refusal reloads the dates. Ops 9c5b2ee, not deployed.
- "Sin caducidad" is said once in the confirmation, not on each row as on the board: most of the stock has no date.
- An expired lot after the first: only the first lot's size is known, so the row warns past it.
- Not tested: a real transfer or opening, the failures on screen, and a product that can't go (none in the local data).
- After the review of 40d1f5e: a server error or unreadable answer also reads "No hubo respuesta" (it may have been sent); the loose total
  comes from the server; one send at a time; the result says when something wasn't sent; the notes say how lots really leave (oldest received first).
