# "Mismo precio desde…" in the product detail

Board: `Main` (price card). A quiet gray line with "Revisar", which opens Editar precio. Branch: `feature/stale-price`.

## Rule (`StalePrice`)
- The price hasn't changed in 6 months or more (ours: the board sets no number) and the product costs at least 1% more than when it was set.
- "Then" is the latest cost, from any supplier, up to the moment the price was set; if there's none, the first one later that same day (a new product's cost is saved just after its price). Neither: no line.
- Never together with the low-margin warning, which wins.

## Ops (Fredy's OK 2026-12-25 to build locally; production needs another OK)
- `priceSince` on GET /products/:id: ISO date or null, not for cashiers (built locally, not committed). A trigger sets it only when the price really changes.
- Existing products start at null, so without past dates the line stays silent until 6 months after it's live.
- Our sales can't give past dates (since 2026-11-08, after discounts). Square's order history might, but reading the real account needs the production token: ask Fredy. Filling them in writes to production: ask Fredy.

## Steps
- [x] `StalePrice`, with tests
- [x] Read `priceSince` and show the line, with Revisar for who may edit the price
- [x] Seen on screen as owner (test date on a local product, removed after): light, dark, large text, Revisar
- [ ] Reviewer approval, phone check, merge (ops on production first)

## Found on the way
- A price changed in Square itself doesn't reach the app: there's no price webhook, nothing runs catalog sync, and it's refused once a store has cut over (ops, 2026-12-25).
