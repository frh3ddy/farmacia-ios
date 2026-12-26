# Horas pico board

Board: `docs/design/boards/HorasPico.dc.html`. Branch: `feature/horas-pico-board`, on top of `feature/recepciones-board`.

## Rules (the board)
- Owner and manager. Orders charged at the session's store in 30 días, 90 días (opens here), 1 año or 2 años.
- The three busiest hours with their orders; then the grid: hours down, days across (Monday first), five tones.

## Choices the board doesn't draw
- The store is named once, in the intro.
- The grid covers the first to the last hour with orders, not always 8 to 21.
- VoiceOver reads each hour's row with its orders. The grid's labels stop growing at the largest text sizes; the three busiest hours do grow.
- No orders in the period shows "Sin pedidos".

## Steps
- [x] `BusyHours`: top hours with orders, tones, spoken rows, with tests
- [x] Screen; `EmptyRow` removed (nothing else used it)
- [x] Reviewer approval, phone check, merge (PR #30)

## Tapping an hour (branch `feature/horas-pico-hora`)
Not on the board; Fredy asked for it (2026-12-25). Above the grid: the hour, its orders and its share of that day's orders.
No average per week: the API doesn't say whether Square's history covers the whole period.
- [x] `BusyHours.slot` and `share`, with tests; the grid's cells select
- [ ] Reviewer approval, phone check, merge
