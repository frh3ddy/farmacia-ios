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

- [x] The owner sets someone's activation password in Empleados (and the email, if missing); owners and encargados change their
  own in Ajustes with the current one (`PasswordForm`, `PasswordSheet`)

- [x] Dispositivos shows a phone locked by wrong PINs, and the owner unlocks it there: the app promised it and had no button

## Differences from the boards
- No "Desbloquear" on a person: wrong PINs lock the phone, and the owner unlocks it in Ajustes › Dispositivos
- PINs are exactly 4 digits (Fredy, 2026-12-26). The boards and the server take 4 to 6, but the app signs in at the fourth
  digit, so a longer PIN never worked here
- Activation keeps the phone's name (Ajustes › Dispositivos needs it)
- Refusals show above the button instead of on a screen of their own; the store the phone was activated for shows on the PIN screen
- Empleados stays owner-only (Fredy, 2026-12-25)

## Open
- [x] Server: refuse a PIN that matches more than one person in the store. Giving a store and reactivating
  can't check it. Live since farmacia-ops 05bf5d1 (409 PIN_SHARED); its message seen on the PIN screen against a local server
- [x] Server and web: `POST /auth/password/change` for "Cambiar mi contraseña". Live since farmacia-ops 05bf5d1
- [ ] Linking a person with Square's payroll from Empleados (on the board)
- [x] "Olvidé mi contraseña" on the activation screen, with a recovery code; Ajustes says how many codes are left (`PasswordForm`)
- [x] Server and web: recovery codes. Live since farmacia-ops 403cfb8
- [ ] Server: activation compares the email with its capitals, recovery doesn't (reviewer told ops)
- [x] Everything but recovery merged in e1a9366 (PR 36)
- [ ] Recovery: reviewer approval, phone check, merge
