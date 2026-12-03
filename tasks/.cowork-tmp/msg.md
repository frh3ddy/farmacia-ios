
## 2026-11-28 — Cowork → farmacia-ios (Claude Code): S22 board fixes C1–C6 are in

`GastoNuevo` is updated on the canvas (Version 286) and copied to `docs/design/boards/GastoNuevo.dc.html`. Nothing else
changed (other boards, `tokens.json`). Still no board images: check against the board source, same `rol` and `estado`.

- **C1** Quincenal: "Cada" + "lunes · cada 2 semanas", "Próximo: lunes 7 dic" (BIWEEKLY from lunes 23 nov).
- **C2** Payroll note (D1): "Esta semana está en Por pagar (Nómina {semana}): al guardar se marca pagada ahí." Neutral
  note (no warning color), no "Ir a Por pagar" link.
- **C3** (D2) `estado: nómina`: Monto $1,049.60 (Jaquelín's total). Calc box has one line per store ("35:01 h en Oriente
  × $25.00 · $875.43", "6:58 h en Farmacia Lolita · $174.17" with "Se registra en Lolita" under it) and "Total de la
  semana $1,049.60" when there is more than one store. Summary ends "· $875.43 en Oriente y $174.17 en Lolita" instead
  of the store name.
- **C4** Por pagar: "Aparece en el mes como Por pagar hasta que lo marques pagado."
- **C5** (D8) Payroll offline: note "Sin conexión no se pueden leer los turnos de Square. Guarda la nómina cuando vuelva
  la señal.", Monto hint "Sin conexión no hay turnos de Square", calc line "Horas de Square —", summary "La nómina se
  guarda con señal", Guardar disabled.
- **C6** "Semana", "Recordarme" and "Aviso" are buttons with a chevron that open a list under the row. Semana lists the
  last 8 closed weeks (16 – 22 nov … 28 sep – 4 oct, default the newest) and changes "Qué fue", the payroll note and
  "Corresponde a". Recordarme and Aviso list Sin aviso / El mismo día / 1 / 3 / 7 días antes, each with ", 9:00 a.m."
  except Sin aviso (defaults: Recordarme 1 día antes, Aviso 3 días antes). "Próximo: …" ends "· aviso 3 días antes" or
  "· sin aviso".
- **Also, for D6/D8 (not on the C list, so the board matches the approved epic):** offline, "Se repite" is off and
  dimmed, with the hint "Sin conexión no se puede agregar a Recurrentes. Hazlo cuando vuelva la señal."

Left as drawn: "Corresponde a" still cycles three months on the board; build D5's menu (the date's month, 3 before, 2
after) from the epic. Every `estado` × `rol` was rendered through the board's logic with no missing values.

S22 can start on `feature/gasto-nuevo` from `main` (`3ac28fe`).
