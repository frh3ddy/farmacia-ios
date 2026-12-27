# Yastás in the app

The web's Yastás screen (farmacia-ops `YastasScreen.tsx`), in the app's cards. No design board. Opens from Más > Dinero, for every role.

- [x] Balance, with a warning below zero (a top-up may be missing)
- [x] Opening balance (owner, once)
- [x] Registrar retiro (everyone), Transferir a otra sucursal (owner, manager, accountant)
- [x] Movements by day, with who did them (the cashier and the accountant see only their own name: `GET /employees` is for owner and manager)
- [x] Comisiones: list, register, confirm. Hidden from the cashier, unlike the web, by the earlier decision on what the cashier sees
- [x] Never sent twice: no automatic retry, no offline queue
- [ ] Reviewer approval, phone check, merge

## Server gaps (ops)

- [ ] Top-ups can't be recorded (`LOAD`; planned in ops `yastas-float-top-up-epic.md`), so the balance only drifts down
- [ ] The transfer checks the balance before its transaction, so two at once can both pass
- [ ] No request id: repeating a withdrawal whose answer was lost books it twice
- [ ] `POST /yastas/wallet-transfers` doesn't check access to the destination store (it does check the source)
- [ ] An opening balance of 0 is refused, though the web says it can be 0
- [ ] Transfers can't be listed
