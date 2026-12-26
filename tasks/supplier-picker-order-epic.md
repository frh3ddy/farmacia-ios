# Order of the supplier picker (plan)

Fredy (2026-12-25): "a suppliers picker custom order or order by most use/pick". Not on any board. Fredy approved the plan on 2026-12-26:
each store counts its own receivings, and pins stay on each phone. Branch: `feature/supplier-picker-order`, on top of `feature/bienvenida`.

Today: every supplier A to Z, "Sin proveedor" first, search at the bottom. Used by Recibir (form and scanner), Nuevo producto
and Agregar proveedor. All of them share `SupplierPickerView`, so one change covers all.

## Proposal
1. **Más usados** on top: up to 5 suppliers with the most receivings at the session's store in the last 90 days; ties, the most
   recent one. Fewer than 5 with receivings: only those.
2. **Fijados** above them: a pin (swipe) keeps a supplier on top, dragged into any order. Kept on the phone, for every store on it.
   A pinned one doesn't repeat in Más usados.
3. **Todos** A to Z below, complete, so nobody has to guess where a supplier went.
4. Searching shows one plain list, best match first.

Why both: most used needs no work and is right on the first day; pins fix the cases where it isn't. An order made only by hand
would have to be maintained for every new supplier.

## Steps
- [x] Server built (ops, feature/supplier-receiving-counts 3318dd8): one product line received counts as one
- [x] Server live (ops main 42470b1, 2026-12-26)
- [x] The scanner's "¿De quién recibes?" uses the same list (`SupplierList`)
- [x] `SupplierOrder` in FarmaciaKit: the three sections and the search, with tests
- [x] Picker with sections; pins on the phone
- [x] Without the server's counts (old server, offline): Fijados and Todos only

- [x] Fredy, 2026-12-26, after trying it: "Más usados" is now "Frecuentes", the pinned ones have a pin instead of the "Fijados"
  title, and "Sin proveedor" is last
- [ ] Reviewer approval, phone check, merge
Seen in the simulator: the three sections with the real local counts, and pinning by swipe.
Also seen: unpinning, pins kept after reopening.
Not seen: moving a pin, searching, dark, large text.
