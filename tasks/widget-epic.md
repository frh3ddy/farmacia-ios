# Widget "Por pagar"

Board: `Widget`. Small and medium on the home screen, rectangular and circular on the lock screen.

## How it works
- `DueWidget` (FarmaciaKit) decides everything shown. The app saves it in the app group each time it reads
  `GET /expenses/upcoming` for the reminders (`PaymentReminderCenter.reschedule`), also when reminders are off.
- The widget has no session, so it can't ask the server. It says when its data was read, and from two days on asks to open the app.
- The days ("hoy", "en 2 d") go on by themselves at the store's midnight.
- Same rule as Avisos: it follows the last person who signed in. A cashier or deactivating the phone empties it.
- Payroll is saved without its amount (wages never go to disk); the total says "+ nómina".
- Tapping it opens Gastos (`farmacia://gastos`).

## Steps
- [x] `DueWidget` with tests
- [x] Extension target `FarmaciaWidget`, app group per build (`group.com.farmacia.ios[.dev]`)
- [x] Ajustes › Avisos y widget: Sucursal en el widget (owner), Montos en la pantalla bloqueada
- [ ] Sign it for a phone: needs an account in Xcode › Settings › Accounts (new profile for `.widget`, app group in both)
- [x] `scripts/renew-profile.sh` also watches the widget's profile
- [ ] Reviewer approval, phone check, merge

## Seen in the simulator
Small and medium, light and dark, both stores and one, tap → Gastos, a cashier's sign-in empties it.
Not seen: lock screen sizes, old data, large text, manager and accountant.
