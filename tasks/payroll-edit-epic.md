# Correct or delete a payroll payment

Fredy, 2026-12-27: "do the 3" (payroll payments first, then the unused screens, then the first-time setup screen).
Before, Gastos grouped a week's payroll in one row that could only be marked as paid. No server change: PUT and DELETE
/expenses/:id already take payroll (delete: owner and accountant), and the server's one-payment-per-week check looks at
what's saved, so a deleted week can be paid again.

- [x] `PayrollPayment.list` (names, order, status) and `ExpenseEditDraft` for payroll: only amount, day and paid are sent
- [x] `PayrollPaymentsSheet`; a retry when Square doesn't give the names
- [x] Simulator as owner: amount, mark paid, delete down to the last one, no names
- [x] Fredy, 2026-12-28: a manager only marks payroll as paid, as before; owner and accountant correct and delete
- [x] Server (ops): PUT /expenses/:id on PAYROLL from a manager accepts only `{"isPaid": true}`, else 403 `PAYROLL_OWNER_ONLY` (live 2026-12-28, farmacia-ops c80d252, merge 420e7f5)
- [x] Accountant, dark mode and large text
- [x] Unused screens and types removed (1,504 lines); the first-time setup screen restyled
- [x] Lost connection on Guardar or Eliminar: the sheet stays with the error and what was typed (reviewer); date change
- [x] Phone check (Fredy, 2026-12-28, Release build of 76b33ca): real names show; a manager sees the payments but can't open them
- Server, not asked: PUT /expenses/:id would accept another type or period for a payroll payment; the app never sends them
