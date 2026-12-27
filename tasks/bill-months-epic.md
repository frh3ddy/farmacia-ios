# The months a bill counts in

Fredy, 2026-12-27: Luz (CFE), every 2 months, paid Dec 27, counted in Oct and Nov; it should be Nov and Dec. Inicio said
"Faltan por pagar" for the February bill while Gastos showed nothing owed.

- [x] Inicio: a bill due after this month is said apart, with its date
- [x] Gastos: "Falta pagar del mes" counts bills due up to a year later; Por pagar still lists 30 days
- [x] `BILL_MONTHS_WITH_DUE` ("A los meses del recibo, con el del pago"), only for every 2 months and yearly
- [x] "Editar gasto" (Fredy asked how to change or delete one): `PUT /expenses/:id` with only what changed, so it stays linked to its bill; `DELETE` for owner and accountant
- [x] A payroll payment saved as "Por pagar" can be marked paid from its row (Fredy had one; the old form saved them so by default)
- [ ] Payroll payments still can't be edited or deleted in the app
- [x] Seen in the simulator against ops on :3001 with the same bill
- [ ] ops deploys the rule. **Merge and install only after that**: the server refuses it until then
- [ ] Both phones on the new app before anyone saves the rule: the old app reads it as unknown and saves DUE_MONTH on any edit
- [ ] Reviewer approval, merge, install
- [ ] Fredy, in the app: correct the Dec 27 payment to Nov 1 - Dec 31, then switch Luz to the new option

Inicio's amount is up to today ($139); Gastos' is the whole month ($159.50).
`ExpenseDetailView` / `ExpenseFormView` / `ExpensesViewModel` aren't opened from anywhere since S21; removing them needs Fredy's OK.
- [x] Merged (4c7959c) and installed on both phones 2026-12-27
- [x] The rule's example uses the bill's own next payment (Fredy read "27 dic … octubre y noviembre" on a bill due January 1)
