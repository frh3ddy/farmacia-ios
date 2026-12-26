# Avisos (payment reminders on the phone)

Board: `Widget` (its settings screen and the notification). Branch: `feature/avisos`. The widget itself comes after.

## Decisions
- Fredy (2026-12-25): the owner gets both stores and the general bills; one more reminder the day after an unpaid due date; reminders follow the last person who signed in (a cashier's sign-in removes them, a manager gets only their store).
- Defaults where the board is silent: one notification per bill; always 9:00 a.m. store time (the rules save no other hour); after "Ahora no" the row in Ajustes asks again; cashier has no Avisos; amounts are hidden unless turned on; the text is the one the recurrente editor already previews.
- The row is "Avisos" and "Sucursal en el widget" is left out until the widget exists.
- iOS keeps 64 pending notifications per app: the nearest ones are scheduled, leaving room for "Recordarme mañana".

- Payroll never says how much, even with amounts on (the board shows it): iOS keeps pending notifications on disk, and wages never go there.
- A domiciliado says "se cobra hoy" on the day, not "se cobró": it is written in advance.

## Steps
- [x] `PaymentReminders` (which, when, what text), with tests; the recurrente editor's preview uses the same text
- [x] `PaymentReminderCenter`: after signing in, when Gastos or Recurrentes load (so after a payment or a rule change), on returning to the app
- [x] Avisos screen (`RemindersView`): permission, amounts
- [x] Tapping a reminder opens Gastos, after the PIN if needed
- [x] Seen in the simulator: the real schedule iOS holds, the tap with the app open and closed, a cashier's sign-in clearing it, the ask card (light, dark, large text)
- [ ] Not seen: the denied card, a reminder arriving by itself at 9:00, payroll and general bills, manager and accountant, paying a bill, deactivating the phone
- [x] Reviewer approval, merged (PR #34)
- [ ] Phone check: the 9:00 reminder arrives by itself
- [ ] The widget (needs an extension target); then rename the row "Avisos y widget"

## Known limits
- The phone only knows what it last read: a bill paid on another phone still reminds here until the app is opened.
- A payroll week appears on the server when it starts, so its reminder needs the app opened that week.
- The tap opens Gastos of the store you're in; a bill of the other store needs a store change (the reminder names it).
- Payroll fully paid before its week ends can still say "Hoy toca pagar la nómina": an empty payroll is ambiguous until the week closes.
- A one-off expense's reminder isn't removed when that expense is paid (it was already so).
- A tap rebuilds Más: a form open there is lost.
- If the server charges a domiciliado before 9:00 and the app is opened in between, that day's note is dropped.
