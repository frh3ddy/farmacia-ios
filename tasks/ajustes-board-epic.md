# Ajustes

Board: `Ajustes`. Branch: `feature/ajustes-board`.

## Decisions
- Rules: owner changes them, manager reads them; contador and cajero get session and phone only (the server refuses them).
- Left out of the board: "Conteo inicial" (it's Conteo general, in Inventario), "Avisos y widget" (no screen yet), the device count, today's 729 suggestions, and "¿Cómo funciona?" (its example needs a simulation the server doesn't offer; the receiving sheet explains each option).
- Kept from before: Filas compactas. The store's name shows once.
- Only changed rules are sent. A reload never drops unsaved changes; changing store does.

## Steps
- [x] `StockRules`, `StockRulesDraft`, with tests
- [x] Screen, saving, and Quién recibe (the sheet from Configurar)
- [x] The store's margin limit in the product detail's warning and in Costos y proveedores
- [x] Seen as owner on the local server: light, dark, large text, change and save
- [ ] Not seen: manager, contador, cajero, a failed save, a limit other than 20% in the product detail
- [x] Reviewer approval, phone check, merge (PR #33)

## Open
- [ ] Resultados' product list still marks low margin under 20% (it says so on screen); it can cover several stores with different limits.
- [ ] The accountant sees 20% in the product detail: the server doesn't let them read the setting.
