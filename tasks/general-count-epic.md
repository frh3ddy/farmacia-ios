# Conteo general epic (was Conteo inicial)

Fredy, 2026-12-24: it was a one-time recount after the migration, but it's useful once a year. New name, a report at the
end, and there decide whether the differences affect profit or only correct the stock.

## Steps
1. [x] Name: "Conteo general" in the app. Code names (`OPENING_COUNT`, `OpeningCountView`) stay.
2. [ ] Ops: the server's texts and the web still say "conteo inicial".
3. [ ] Report at the end: missing and extra units and their cost, by product; not counted; set to 0.
4. [ ] Terminar asks: only correct, or count it as loss/gain. Needs ops: today each difference is saved as
   `OPENING_COUNT` (out of shrinkage and the P&L) the moment it's counted, and ending changes nothing.
5. [ ] Past counts, to compare years.

## To decide (Fredy)
- One answer for the whole count, or per product.
- The month it lands in: when the count ends (proposed) or the day each product was counted.
- Whether it can be changed after ending.

## Ops' proposal (2026-12-24, nothing built)
- New `InventoryAdjustment.stockCountId`, set on every count adjustment: today a recount leaves the earlier one linked to nothing.
- The choice changes types, not reports: "solo corregir" keeps `OPENING_COUNT`; "afectar la utilidad" turns them into
  `COUNT_CORRECTION` (missing = loss, extra = recovery). Square isn't sent anything again.
- Date: the day the count ends. Nothing is written into an earlier month; there's no month close in the app.
- `GET /inventory/stock-counts/:id/report`, before and after ending: units and cost per product, totals, set to 0.
- Missing units at FIFO cost; extra ones at the cost sent, else the store's latest batch, else the supplier's.
- Changing it later: owner only, with an audit row; it rewrites the profit of the month the count ended.
- `GET /inventory/stock-counts` to list past counts. Those made before this stay "solo corregir".
