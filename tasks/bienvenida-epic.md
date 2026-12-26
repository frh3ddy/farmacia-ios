# Bienvenida (first sign-in per role)

Board: `Bienvenida`. Branch: `feature/bienvenida`, on top of `feature/preferred-supplier`.

## Rules
- Once per person on each phone, after their PIN and before the tabs. No skip: one button, "Empezar". Deactivating the phone forgets who saw it.
- Everyone already using the app sees it once, after the update.
- The cashier starts in Productos, the rest in Inicio.
- The owner also sees what the store still needs, with a button to Configurar. Without connection that part doesn't show.

## Where it differs from the board
- Encargado: no "Atender a tu equipo"; the owner unlocks PINs (Fredy: Empleados is owner-only).
- "Conteo general", not "conteo inicial". Contador: no Recepciones (the app doesn't show it to them).
- Roles by their name in the app ("cajero", "encargado"), and no person's name for who does the rest.
- Symbols instead of two letters, as in Más.
- With access to one store: nothing about switching. Traspasar stays, as in Inventario.

## Steps
- [x] `Welcome`, with tests; `WelcomeView`
- [ ] Reviewer approval, phone check, merge
Seen in the simulator: the four roles (cashier in dark, contador with large text), "Falta configurar" and its button, "Empezar" to each one's first tab, and not showing again at the next sign-in.
Not seen: switching store from Configurar inside the welcome, the bottom of the screen with large text.

## Gastos and Recurrentes as contador and encargado (2026-12-26)
Checked in dark: what each role sees and can change is right. Fixed: "Por pagar" and "Gastos del mes" started left of their cards, and
Recurrentes' intro was bold. Not seen: without connection (the simulator uses the Mac's network).
