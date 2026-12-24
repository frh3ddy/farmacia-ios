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
| Productos toolbar (clock) | `GlobalActivityHistoryView` | the store's own list |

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
3. [ ] Every entry point opens it on the right tab (design).
4. [ ] Corregir costo to the board: cents field, impact, big-jump warning; the 409 shown in place (design).
5. [ ] Revisar cambios: sales, traspasos and supplier cost need a server preview (design, then ops if Fredy agrees).
6. [ ] The store's Movimientos: Spanish, paging, 30-minute grouping, entry point (design, `MovTienda`).
7. [ ] Square failure and its retry (design).
