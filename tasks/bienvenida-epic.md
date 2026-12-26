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
- With one store: nothing about switching or transferring.

## Steps
- [x] `Welcome`, with tests; `WelcomeView`
- [ ] Reviewer approval, phone check, merge
