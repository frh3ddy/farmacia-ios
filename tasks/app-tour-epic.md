# Tour before activation

**Asked by Fredy, 2026-12-31**: an onboarding with the main features and sample data before the activation screen.
Branch: `feature/app-tour`, on top of `fix/iphone-portrait`. No board: built from the app's shared pieces.

- [x] `AppTour` (FarmaciaKit): four pages of made-up data; the sample lots always expire in the next two months.
- [x] `AppTourView`: swipe or "Siguiente", "Saltar" until the last page, then "Activar este teléfono".
- [x] Shown once per phone (`recorrido.visto`); "Ver cómo funciona" on the activation screen opens it again.
- [x] `CapsuleLabel`: the welcome's pill button, now shared.

## Not included

- [ ] A demo mode (the real screens with sample data, without an account). App Review still needs a demo account.
- [ ] A board from design, if Fredy wants illustrations or another look.
