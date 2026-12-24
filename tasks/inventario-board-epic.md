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
2. [ ] Para traspasar: choose, edit, add to the saved list.
3. [ ] Traspasar to the board, keeping `TransferDraft`'s rules.
4. [ ] En camino: count what arrived, missing units, Square failures.
5. [ ] Abrir caja and Sueltos to their boards.
6. [ ] The tab: tiles, Pendiente, Hoy, Movimientos recientes (`StoreMovements`).
7. [ ] Conteo inicial from Pendiente.

## Kept over the boards (Fredy)
- The app's text sizes. The store shows once per screen. Owner and manager only.

## Asked design (2026-12-24, waiting)
Where Contar goes, what Ajustar o merma opens without a product, what Hoy counts, empty and failed states, more than two
stores, several shipments on the way, automatic openings, and which parts are shared components.
