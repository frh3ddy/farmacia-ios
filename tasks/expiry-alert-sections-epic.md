# Epic: Vencidos y por vencer, by what to do

Fredy, 2026-12-28: say "vence en enero" instead of "en n días"; people don't want a medicine in the month before its
printed month; fewer alerts for what will sell anyway. Approved that day: the new wording, the three sections, and
keeping the 1st of the printed month as the day a lot comes off the shelf. Then the discounts: 15–20% on the surplus in
Vender pronto, 30–50% in Última oportunidad.

Branch: `feature/expiry-alert-sections` (on top of `docs/payroll-phone-check`, 854a6ec, so that line ships with it).

## Rules

A lot is saved as the 1st of its printed month. Sections by calendar month, not by a count of days:

| Section | Lots | In December 2026 |
|---|---|---|
| Retirar | `daysUntil <= 0`, as today (`Expiry.tone`) | printed December or before |
| Última oportunidad | not expired, this month or next | printed January |
| Vender pronto | two or three months ahead | printed February and March |

- A lot saved with a full date later this month goes in Última oportunidad: it isn't expired yet, here or on the server.
- A product with lots in two sections shows in both and counts once, as today.
- Cashiers see no cost, as today.

## Part 1: wording and sections (app only)

Logic in `FarmaciaKit`, tests in `ExpiryAlertsTests`. Nothing to migrate: `ExpiryAlerts` is already in the package.

1. [x] Month distance. *Given 28 Dec 2026 and a lot of 1 Jan 2027, should be 1 month ahead* (year change; late evening
   in Mexico City stays on the local day; the expiry is read in UTC, as in `Expiry`).
2. [x] Sections. *Given lots of Dec, Jan, Feb and Mar on 28 Dec, should put them in Retirar, Última oportunidad, Vender
   pronto and Vender pronto*. Then: 31 Dec → 1 Jan moves the January lot to Retirar and February to Última oportunidad;
   20 Dec seen on 10 Dec is Última oportunidad; April seen on 31 Dec isn't listed.
3. [x] Row text. *Given 2 units of 1 Jan 2027, should say "2 uds · vence en enero"*. Then: printed this month, "vence
   este mes"; before, "venció en octubre"; another year and 12 or more months ago, with the year; several lots, "6 uds
   en 2 lotes" and the first month.
4. [x] Order. *Given two rows of the same month, should put the one with more money first* (units for a cashier).
5. [x] Root summary. *Given 3 expired units and 6 of January, should say "3 uds por retirar · $123.00 a costo · 6 vencen
   en enero"*.
6. [x] Request window. *Given 1 July, should ask for enough days to include 1 October*: 92, not 90. With 90 the third
   month would be missing for the first days of some months. Productos' chip stays at 90, so the two counts can differ
   for those days.
7. [x] UI: three sections in `ExpiryAlertsView`, each with one line saying what to do:
   - Retirar: "Regístralos como merma desde el producto."
   - Última oportunidad: "Casi nadie los quiere un mes antes de vencer. Revisa si el proveedor los acepta; si no, 30–50%
     de descuento."
   - Vender pronto: "Ponlos al frente. Cuenta el lote en el estante y da 15–20% de descuento solo a lo que no se venderá
     a tiempo."
   Simulator, 2026-12-28, owner, both stores: list → product → back, dark mode, very large text (the section's count no
   longer splits next to a long title). Not seen as a cashier: only the tests cover the rows without cost.
8. [x] A lot counts as expired on the 1st in `ProductDetailView` too (`Expiry.isExpired`): that day Ajustar offered daño and
   didn't count the units.
9. [x] README. Design and the reviewer told on 2026-12-28; `graphify update .` in the main checkout after the merge.

## Part 2: leave out what will sell in time (needs ops)

- Sell-by is one month before the saved day: a February lot has to sell by 31 December.
- Per product and store: units expected to sell by then = the alerts' existing daily rate × days left. Give them to the
  lots that expire first. What's left of each lot is its surplus.
- Only for Vender pronto. Surplus 0: hidden, with a count at the end ("2 lotes se venderán a tiempo"), so nothing
  disappears without a word. No rate (new product): always shown.
- Computed on the server, next to the rate it already has (`transfer-suggestions.ts` caps by expiry in a similar way),
  as optional fields on `GET /inventory/aging/expiring`; the app shows "Sobrarían 4 de 10". Older server: no fields,
  every lot is shown.
- First test: *given 10 units, 0.2 a day and 30 days to the sell-by, should leave 4*.

Expected effect is small: on the local database (stats of 2026-12-07) only 2 of 145 lots printed January to March would
sell in time. Most are one or two units of slow products.

## Part 3: discounts

- [x] Percentages (Fredy, 2026-12-28), shown as advice in each section. The app doesn't change any price.
- Until part 2, staff decide what won't sell in time. No discount on what will.
- Sales use up the lot received first, not the one that expires first, so a frequent seller's lot may already be gone:
  that's why Vender pronto says to count it on the shelf first.
- To find out: which suppliers take returns, and how long before the expiry.

## Part 4: the same wording everywhere (Fredy, 2026-12-28)

- [x] One rule, `Expiry.when`: "vence en enero", "vence este mes", "venció en octubre"; the year only when it's another
  one and more than six months away ("vence en julio de 2027"). Alertas uses it too, so a lot of December 2025 seen in
  2026 now says its year. `Expiry.label` and `countdown` are gone.
- [x] Product screen (notice and lots), the quick sheet's lots ("cad. jun 2027"), a batch's detail ("jun 2027"), Productos'
  Por vencer rows ("6 uds por vencer" · "Vencen en enero"), Abrir caja, Traspasos (lots, warnings, suggestions, arrivals).
- [x] A lot past its 1st says "vence este mes · por retirar" where only the red said it can't be sold: the product's lots
  and Traspasos (`Expiry.lotStatus`; found by the reviewer).
- Only words changed: how soon counts as soon, and what's blocked, are still worked out in days.
- Kept: bills and the session (they have a real day), a lot's manufacturing date, and the inventory value report's "Vence en
  los próximos 90 días", because its amount is exactly those 90 days.
- Simulator, 2026-12-28, owner: Alertas and the product screen. The other screens only by their tests.

## Follow-ups

- Productos' Por vencer chip keeps its 90 days.
- [x] Receiving a shipment: a lot that expired on the way was told to go at the front of the shelf. Now "1 llega vencido: …
  Recíbelo, no lo pongas a la venta y regístralo como merma", in red and first (`ShipmentExpiry`, branch
  `fix/expired-arrival`). Not seen in the simulator: it needs a shipment on its way with an expired lot.
- Photo-reading tests fail on this Mac since 2026-12-28 (Vision `e5rtError`, the same on `main`): run them again after a
  restart.
