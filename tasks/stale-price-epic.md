# "Mismo precio desde…" in the product detail

Board: `Main` (price card). A quiet gray line with "Revisar", which opens Editar precio. Branch: `feature/stale-price`.

## Rule (`StalePrice`)
- The price hasn't changed in 6 months or more (ours: the board sets no number) and the product costs at least 1% more than when it was set.
- "Then" is the latest cost, from any supplier, on or before the day the price was set. None: no line.
- Never together with the low-margin warning, which wins.

## Ops (Fredy's OK 2026-12-25 to build locally; production needs another OK)
- `priceSince` on GET /products/:id: date or null, not for cashiers. A trigger sets it only when the price really changes.
- Existing products start at null, so without past dates the line stays silent until 6 months after it's live.
- Our sales can't give past dates (since 2026-11-08, after discounts). Square's order history might: ops is checking, read-only. Filling them in writes to production: ask Fredy.

## Steps
- [x] `StalePrice`, with tests
- [ ] Read `priceSince` and show the line, once ops sends the field's format
- [ ] Reviewer approval, phone check, merge (ops on production first)
