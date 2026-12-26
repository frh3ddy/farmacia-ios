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
