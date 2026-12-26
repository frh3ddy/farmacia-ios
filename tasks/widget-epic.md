# Widget "Por pagar"

Board: `Widget`. Small and medium on the home screen, rectangular and circular on the lock screen.

## How it works
- `DueWidget` (FarmaciaKit) decides everything shown. The app saves it in the app group each time it reads
  `GET /expenses/upcoming` for the reminders (`PaymentReminderCenter.reschedule`), also when reminders are off.
- The widget has no session, so it can't ask the server. It says when its data was read, and from two days on asks to open the app.
- The days ("hoy", "en 2 d") go on by themselves at the store's midnight.
- Same rule as Avisos: it follows the last person who signed in. A cashier or deactivating the phone empties it.
- Payroll is saved without its amount (wages never go to disk); the total says "+ nómina".
- A bill the server charges by itself says "se cobra hoy" and is gone the next day, never overdue.
- Tapping it opens Gastos (`farmacia://gastos`).

## Steps
- [x] `DueWidget` with tests
- [x] Extension target `FarmaciaWidget`, app group per build (`group.com.farmacia.ios[.dev]`)
- [x] Ajustes › Avisos y widget: Sucursal en el widget (owner), Montos en la pantalla bloqueada
- [x] Signed Release archive: app and `.widget` profiles both have the app group
- [x] `scripts/renew-profile.sh` also watches the widget's profile
- [ ] Before merging: the `.widget` profile must include both phones. Today it only has the iPhone 13 Pro, so installing on lolita
  would fail. With Xcode signed in, build Release for lolita's id once, then archive again. The daily renewal builds whatever is
  on main; if that fails, both phones lose the app when the profile ends (2027-01-02 11:18 a.m.)
- [ ] Reviewer approval, phone check, merge

## Seen in the simulator
Small and medium, light and dark, both stores and one, tap → Gastos, a cashier's sign-in empties it.
Known limits: with "Las dos" a long lock screen line may cut off the store. "Montos en la pantalla bloqueada" is for the lock
screen sizes; the medium size can also be seen from a locked phone (Today view), where its amounts are marked private and iOS
decides whether to hide them.
Not seen: lock screen sizes, old data, large text, manager and accountant.
