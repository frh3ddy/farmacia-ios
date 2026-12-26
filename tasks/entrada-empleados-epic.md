# Sign-in, Empleados and loading states

Asked by Fredy on 2026-12-26. Boards: `Empleados`, `Activar` (design, same day).

## Done
- [x] The scanner's supplier list is the picker's: pins, most used, all (0bb7821)
- [x] Ajustes › "Al entrar, abrir": the store that opens after the PIN, per person and phone (679e2b1)
- [x] Empleados: role tags per store, last sign-in, Necesitan algo, role guide (22bca49, 0523d84)
- [x] Owner changes a role per store, gives or removes a store, reactivates someone; each access change is confirmed first (0523d84)
- [x] Activation: button above the keyboard, Siguiente between fields, show password, errors in place that say who fixes them (8dfc0bd, 0523d84)
- [x] PIN screen: same look, wrong PIN and locks under the dots, the phone's store (8dfc0bd, 0523d84)
- [x] First loads show the shape of the content (`SkeletonCard`) wherever a card or a list replaces it; still, because the design system has no idle animation (f323279)

## Differences from the boards
- PINs are exactly 4 digits. The boards and the server take 4 to 6, but the app has always signed in at the fourth digit, so a
  longer PIN never worked here. Fredy decides: keep 4, or 4 to 6 with an Entrar button
- Activation keeps the phone's name (Ajustes › Dispositivos needs it)
- Refusals show above the button instead of on a screen of their own; the store the phone was activated for shows on the PIN screen
- Empleados stays owner-only (Fredy, 2026-12-25)

## Open
- [ ] Someone locked out shows only in their own screen: `GET /employees` doesn't send `lockedUntil` (ops)
- [ ] Giving a store doesn't check that the PIN is free there (`assignLocation`, ops)
- [ ] Setting a person's activation password: the server has it, no board and no screen
- [ ] Linking a person with Square's payroll from Empleados (on the board)
- [ ] Reviewer approval, phone check, merge
