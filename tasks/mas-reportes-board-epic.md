# Producto no encontrado, Más and Reportes

Boards: `Escaneo` (no encontrado), `Mas`, `Reportes`. Branch: `feature/mas-reportes-board`. Order chosen by Fredy 2026-12-25.

## Decisions
- Figures and badges are the session store's, not both stores': each report opens on that store, so the number matches what it opens. The board says "las dos".
- The store's name isn't repeated in each row (shown once per screen).
- Empleados stays owner-only; the board also gives it to the manager; Fredy kept it owner-only (2026-12-25).
- Empleados' badge counts people without a PIN. The board also counts locked ones: the employees list doesn't send the lock.
- No "Avisos y widget" row until that screen exists. Symbols instead of the board's two letters.
- The accountant gets no badges (board).

## Steps
- [x] Unknown code card (`UnknownCode`): cashiers aren't sent to Nuevo producto; no connection doesn't pass for "new"
- [x] Más (`MoreMenu`): profile, groups, badges, note
- [x] Reportes (`ReportMenu`): a figure per report, and where the four removed reports went (each role is told only what it can open)
- [x] Seen on screen: card as cashier (light, dark, large text) and owner in Recibir (Dar de alta with the code, back, large text); Más and Reportes as owner (light, dark, large text)
- [ ] Not seen on screen: the card without connection; "vencido", "en turno" and "sin PIN" badges; Más and Reportes as manager, accountant or cashier
- [x] Reviewer approval, phone check, merge (PR #32)

## Next boards (order proposed, not confirmed)
- [ ] (in progress, `ajustes-board-epic.md`) Ajustes with the owner's rules (stock-alert settings; the product detail's low-margin limit is fixed at 20)
- [x] Avisos locales (PR #34), then the widget (`tasks/widget-epic.md`)
- [ ] Bienvenida por rol
- [ ] Gastos and Recurrentes: check contador, encargado, dark and offline
