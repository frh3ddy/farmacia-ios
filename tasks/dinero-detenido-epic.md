# Dinero detenido by time without a sale

Board: `Alertas` (2026-12-27). Fredy approved the rule and the groups that day.

**Why:** the old list (`/inventory/aging/signals`) used the oldest lot's age. Most opening stock is dated 2026-11-02, so
about January 1 roughly a thousand products per store would have entered it at once, sold or not.

**Rule**, per product and store: stock on hand, not paused, and no sale in 90 days or more, or none on record. Left out only
when all its stock is from purchases received less than 90 days ago (a new product's initial stock counts as one); the go-live
opening stock and adjustments never count as recent.

- [x] `StalledMoney` reads `GET /inventory/aging/stalled`: server totals, three groups (180+, 90 to 179, no sale on record), pages of 50
- [x] Alertas card: total, the two worst rows, "Ver todas"
- [x] List: one section per group; "Ver 50 más" is a tap, not the scroll (board), so the next group stays reachable
- [x] No "Recibido hace N días" on products without a sale (board): the opening stock's date isn't when it arrived
- [x] A reload, also on the way back from a product, keeps the opened rows (up to 200 per group), and rows asked for while it runs
- [x] Productos' "Sin venta en 90 días" count comes from the same answer
- [x] Server (143b172): the endpoint, and the same rule in `GET /products?filter=atRisk` and the web's aging screen
- [x] Simulator against the server's branch (localhost:3001), owner, Lolita: card, list, 50 more, product and back, dark
- [x] Reviewer approval (ac52802, 57f8125)
- [x] Server live, then merge and install (PR 45, eb979a5, 2026-12-27) (an older server has no such endpoint: the section would say it can't load)
