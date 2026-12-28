# Yastás in the app

The web's Yastás screen (farmacia-ops `YastasScreen.tsx`), in the app's cards. No design board. Opens from Más > Dinero, for every role.

- [x] Balance, with a warning below zero (a top-up may be missing)
- [x] Opening balance (owner, once)
- [x] Registrar retiro (everyone), Transferir a otra sucursal (owner, manager, accountant)
- [x] Movements by day, with who did them (the cashier and the accountant see only their own name: `GET /employees` is for owner and manager)
- [x] Comisiones: list, register, confirm. Hidden from the cashier, unlike the web, by the earlier decision on what the cashier sees
- [x] Never sent twice: no automatic retry, no offline queue
- [x] Reviewer approval, merge (PR 44, ce27a8b)

## Top-ups (branch `feature/yastas-top-up`, needs the server's `feature/yastas-top-up` live first)

- [x] Registrar recarga (owner, manager, accountant)
- [x] Top-ups, transfers and the opening balance in the movements list
- [x] A request id per form: sending it again after a lost answer can't book it twice; if it was edited, the 409 says the first one was saved
- [x] Opening balance of 0
- [x] Server live, reviewer approval, merge (PR 44, ce27a8b)

## Server gaps (ops)

- [ ] A transfer can go to a store the person has no access to (the source is checked)
- [x] Transfers and withdrawals say who made them (on the server's branch, not live yet; null for older ones)
