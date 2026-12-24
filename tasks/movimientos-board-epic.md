# Movimientos epic (boards `Movimientos` S8, `MovTienda` S19)

**Status:** in progress on `feature/movimientos-board`. Design was asked on 2026-12-24 for the logic, the flow, the
missing states and the `MovTienda` board; steps marked (design) wait for that answer.

## Where it appears today
| Place | Opens | Notes |
|---|---|---|
| Product detail, Actividad → Ver todo | `ProductActivityFullView` | last 3 in the card |
| Product detail, Costo pencil (owner, manager) | same, on Todos | |
| Product detail, a lot → Corregir costo | same, on Todos | shown to the manager too, who can't correct |
| Recibir | same, through `ProductActivityLoader` | no retry, no Corregir costo |
| Quick sheet, Actividad reciente | nothing, 3 lines | |
| Productos toolbar (clock; removed, now Inventario → Movimientos) | `GlobalActivityHistoryView` | the store's own list |

## What the server gives (read 2026-12-24)
- Receivings and adjustments, by product and by store: owner and manager only.
- By product: the newest 100 of each, with no cursor. By store: 100 a page (up to 500), dates and `nextCursor`.
- `receivedByName` / `adjustedByName` come in the lists; the app doesn't read them.
- `POST /inventory/receive/:id/cost` takes only `unitCost`. No reason, no preview, no conflict check. It refuses (409)
  when units were transferred, opened into pieces, or sold and returned.
- `POST /inventory/receive/:id/reverse` undoes a receiving only shortly after it was made.

## Problems found
- A failed load is only printed: the screen then says there are no movements.
- "Todos" has no cost and no Corregir costo; "Recepciones" says "Producto Desconocido" (that list has no `product`).
- (fixed in step 2) The store's list had English text ("No activity recorded…", "Recent Receivings", "Unknown Product").
- `TRANSIT_LOSS` isn't in `AdjustmentType`: it shows as "Ajuste".

## Steps (tests first)
1. [x] Rules in FarmaciaKit (`MovementList`): tabs with counts, months, title, meta, quantity, cost line, failed loads.
2. [x] The product's Movimientos to the board; loading, empty and failed states. The adjustment's note, the invoice and the
   Square retry aren't on the board: kept until design answers. Codes the server writes in notes are hidden
   (`AdjustmentType.note`), and `TRANSIT_LOSS` reads "Faltante en traspaso".
3. [x] Entry points: Ver todo opens Todos; the Costo pencil opens Recepciones; a lot's Corregir costo (now owner only)
   opens its receiving's sheet, or Recepciones when that receiving isn't in the loaded list.
4. [x] Corregir costo to the board (`FixReceivingCostView`, `ReceivingCostFix.Change`): cents field that starts empty,
   difference, value, margin, a warning past 30%, then Revisar cambios. A refusal (409) shows its message on top.
5. [x] Revisar cambios' other figures, from OPS's `GET /inventory/receive/:id/cost-preview?unitCost=`
   (`ReceivingCostFix.Preview`): sales already made, losses, the supplier's cost, the product's margin, and a correction the
   server would refuse, with no save button then. Without the route (production until OPS deploys it) it says the rest in
   words. The board's Traspasos line isn't there: the server refuses once units were transferred.
6. [x] The store's Movimientos (`MovTienda`, `StoreMovements` + `GlobalActivityHistoryView`): search, kinds, Hoy / 7 / 30
   días, days with sums, 30-minute groups, traspasos as one row. Opens from the Inventario tab only: Fredy had Productos' clock
   removed (2026-12-24), since the same roles have both.
   It reads every page of the last 30 days. Not built: EN CAMINO / RECIBIDO and "Traspaso de X", because the received
   adjustment doesn't say which shipment or store it came from; two arrivals by one person within 30 min are one row.
7. [x] Square failure and retry: `MovTienda` has them, `Movimientos` doesn't; kept in both.

## Decided while building
- Adjustments use `MovTienda`'s names in both screens (`AdjustmentType.movementTitle`); `displayName` is unchanged elsewhere.
- Not built, because the server has nothing behind them: Motivo, Deshacer, the "este costo cambió" card, Pendiente
  (a cost correction is never queued offline) and the CORREGIDO tag.
- A cost of $0.00 can't be typed in the cents field; before, "0" was accepted.

## Checked
- Simulator, owner, local API: tabs, months, notes, the pencil, the sheet with $50.00 (warning) and the review. Not saved.
- Not seen: a refusal, a failed load, the manager's view, a lot's Corregir costo, from Recibir.
- Store's list on the simulator (owner, local data): 7 días empty, 30 días with 29 rows, a 5-product receiving opened, a
  44-product traspaso as one row. Not seen: a failed load, the manager's view, Reintentar (it would write to Square).
- `reviewer` approved `32b6018` (all LOW); its B to E are fixed. Its A (group arrivals by the id in "Transfer <id> receive")
  isn't used: that id is one per product (`Transfer.productId`), so a shipment would split into single rows. Rows count
  distinct products: one product from two lots arrives as two lines.
- Revisar cambios on the simulator (Tesalon, $140.89 → $120.00, not saved): supplier's cost and margin. Not seen: a
  receiving with sales or losses, and a refused one.
