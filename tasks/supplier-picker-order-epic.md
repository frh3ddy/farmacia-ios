# Order of the supplier picker (plan)

Fredy (2026-12-25): "a suppliers picker custom order or order by most use/pick". Not on any board. Nothing built yet.

Today: every supplier A to Z, "Sin proveedor" first, search at the bottom. Used by Recibir (form and scanner), Nuevo producto
and Agregar proveedor. All of them share `SupplierPickerView`, so one change covers all.

## Proposal
1. **Más usados** on top: up to 5 suppliers with the most receivings at the session's store in the last 90 days; ties, the most
   recent one. Fewer than 5 with receivings: only those.
2. **Fijados** above them: a pin (swipe or long press) keeps a supplier on top, dragged into any order. Kept on the phone.
3. **Todos** A to Z below, complete, so nobody has to guess where a supplier went.
4. Searching shows one plain list, best match first.

Why both: most used needs no work and is right on the first day; pins fix the cases where it isn't. An order made only by hand
would have to be maintained for every new supplier.

## Steps
- [ ] Server: `receivings90d` and `lastReceivedAt` per supplier for the session's store (ops: cheap, no migration)
- [ ] `SupplierOrder` in FarmaciaKit: the three sections and the search, with tests
- [ ] Picker with sections; pins on the phone
- [ ] Without the server's counts (old server, offline): Fijados and Todos only

## For Fredy
- [ ] Is it right to count per store, or both stores together?
- [ ] Pins per phone (simple), or the same on every phone of the store (needs a table on the server)?
