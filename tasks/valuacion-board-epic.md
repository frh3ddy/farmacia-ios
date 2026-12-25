# Valuación board

Board: `docs/design/boards/Valuacion.dc.html`. Branch: `feature/valuacion-board`.

## Rules (design, 2026-12-25)
- Always today: no period.
- Owner: each store and "Las dos". Accountant: each of their stores, never together. Manager: their store, no switch. Cashier: no access.
- "Las dos" adds what is in transit between stores and splits the total by store. The average cost and the ages cover the shelves only.
- Por vencer: "Ya vencido" (from the start of the expiry day) and "Vence en los próximos 90 días", counted by product.
- Desde cuándo está: days since each lot arrived; only "Más de 90 días" is amber.
- Lo que más vale: 5 products; the "más" row opens nothing.

## Choices the board doesn't draw
- Opens on the session's store, as Resultados does.
- The store is named once: by the switch, or on the card when there is no switch.
- Rows open Alertas or the product only for the session's store: both read that store's lots.
- "Las dos" adds an "Otras sucursales" row when a store the owner isn't assigned to holds stock.
- A store that fails shows "No cargó" in the split; no stock shows "Sin existencias".

## Steps
- [x] `StockValue` and `ValuationReport` in FarmaciaKit, with tests
- [x] Screen and loader; old valuation report replaced
- [x] Reviewer approval, phone check, merged (PR #29, c80fb7b)

## Not checked on screen
- A store that fails to load, stock in transit, manager and accountant (their test users were removed).
