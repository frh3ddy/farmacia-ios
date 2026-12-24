# Sueltos with boxes behind them

Fredy, 2026-12-24: a suelto that's low or at 0 isn't short if its box has stock, because a box can be opened.
Sueltos always come from a box; they're never bought.

## Fredy decided (2026-12-24)
1. Only the box alerts, for both. If the box is paused, neither does.
2. Automatic opening (a sale that needs more pieces) skips expired boxes; with only expired ones left, the sale records a shortfall.
3. Transfer suggestions move boxes only. Sueltos can still be sent by hand.
4. No pause suggestions for sueltos with boxes, or for boxes whose sueltos sell.

## Steps
1. [ ] Ops, first and on its own: automatic opening skips expired boxes. Today it takes the oldest received, expired or not.
2. [ ] Ops: the levels, filters, counts, Por pedir and suggestions; `boxesAvailable`, `piecesPerBox`, `boxProductId` on the product row (migration).
   The box's use = its sales + its suelto's sales / pieces per box.
3. [ ] App: a suelto at 0 with boxes reads "Sin piezas · N cajas", with Abrir caja, in the list and the detail. The real count stays.
4. [ ] Show Fredy which boxes start alerting before it goes live.

Local data: 48 links in Lolita, 47 in Oriente, one box per suelto; 8 alerts would go away.
