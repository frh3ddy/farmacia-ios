# Farmacia iOS

SwiftUI iOS application for Farmacia multi-location pharmacy inventory management system.

## Overview

This iOS app provides a mobile interface for managing pharmacy inventory, including:
- Multi-location support with location switching
- Employee PIN-based authentication
- "Al entrar, abrir" (Ajustes, for people with more than one store; `DefaultStore`): the store that opens after the PIN, per person on each phone. Without a choice, the phone's store
- Inventory receiving and adjustments
- Real-time reports and dashboards
- Expense management
- Square POS integration visibility

## Requirements

- iOS 17.0+ (iPhone, portrait only)
- Xcode 15.0+
- Swift 5.9+

## Project Structure

```
FarmaciaApp/
├── App/
│   ├── FarmaciaApp.swift          # Main app entry point
│   └── AppConfiguration.swift      # Environment and app config
│
├── Core/
│   ├── Network/
│   │   ├── APIClient.swift         # HTTP client with auth
│   │   ├── APIEndpoint.swift       # All API endpoints
│   │   └── NetworkError.swift      # Error handling
│   │
│   ├── Auth/
│   │   ├── AuthManager.swift       # Authentication state
│   │   └── KeychainManager.swift   # Secure storage
│   │
│   ├── Storage/                    # Local persistence
│   └── Extensions/                 # Swift extensions
│
├── Features/
│   ├── Auth/
│   │   └── Views/
│   │       ├── AppTourView.swift
│   │       ├── DeviceActivationView.swift
│   │       ├── PINEntryView.swift
│   │
│   ├── Dashboard/
│   │   └── Views/
│   │       ├── MainTabView.swift
│   │       ├── InicioView.swift
│   │       └── SettingsView.swift
│   │
│   ├── Inventory/
│   │   └── Views/                  # receive/adjust forms, opened from product detail
│   │       ├── ReceiveInventoryFormView.swift
│   │       ├── AdjustmentFormView.swift
│   │       └── InventoryViewModel.swift
│   │
│   ├── Reports/
│   │   └── Views/
│   │       └── ReportsView.swift
│   │
│   └── Employees/
│       └── Views/
│           └── EmployeesView.swift
│
├── Models/
│   ├── Employee.swift
│   ├── Device.swift
│   ├── Location.swift
│   ├── Product.swift
│   ├── Inventory.swift
│   ├── Adjustment.swift
│   ├── Expense.swift
│   └── Reports.swift
│
└── Resources/
    └── Assets.xcassets
```

## Authentication Flow

### Device Activation (One-time setup)
0. Only when no account exists yet: "Configura tu farmacia" (`SetupForm`) creates the owner's account (name, email, 8+ character password, 4-digit PIN) and the first store, new or from Square, then fills in the activation
1. Owner/Manager enters email and password. "Olvidé mi contraseña" sets a new one with one of the one-time recovery codes made on the web
2. Backend validates credentials and returns device token
3. Device token stored in iOS Keychain
4. Device is now activated for all employees

### Employee Login (Daily)
1. Employee selects their location
2. Employee enters their 4-digit PIN
3. Backend validates PIN and returns session token
4. Session token stored in memory (4-hour expiry)

### API Authentication Headers
```
Authorization: Bearer <deviceToken>
X-Session-Token: <sessionToken>
```

## Features

### Dashboard
- Inicio shows a period at the session's store, by day, week, month or year with arrows to the one before (opens on this month, or on what Ajustes › "Inicio empieza en" says for this phone; the reports open on the same period, and the stock's value is always today's): what the store leaves (net sales, profit on goods, Yastás, merma, expenses, each as a share of sales), with "¿Cómo funciona?" and for this month only, a note naming its unpaid bills and how much the result will drop (`StoreMonthResult`, `UnpaidExpenses`, `DashboardPeriod`, `PeriodLabel`)
- Ganancia del negocio (every store after general expenses), the stock's value today with what's expired, expiring within 90 days and over 90 days on the shelf (`StockValueSummary`), and links to Recepciones, Merma and Horas pico
- By role, as the server decides: owner and accountant see everything (the accountant without the Recepciones, Merma and Horas pico links); a manager sees sales, profit on goods, merma and stock value, never expenses or net profit; a cashier only sales
- Until a store is set up, the owner sees Configurar {sucursal} on Inicio: employees with a PIN, recurring expenses, Conteo general and who receives from the suppliers, each with a button to do it (`StoreSetup`); who receives is one choice for every store (`ReceivingPlan`)
- A failed refresh keeps the last figures and says what time they're from (`RefreshState`)
- Ganancia del negocio opens the profit report for every store, with general expenses in their own rows; each section's rows add up to its total (`ProfitLossStatement`)

### Inventory Management
Opened from a product (Productos → product → Recibir Inventario / Ajustar Inventario).
- Stock is added only at a store that sells the product: a product sold only at another store shows no Recibir / Encontrado / Devolución there (removals stay available)
- Receive new inventory with cost tracking
- Quick adjustments (damage, theft, expired, found, etc.); an adjustment that adds stock uses the product's last cost, and asks for a unit cost only when the product has none on record
- Count correction by counted total against the store's live stock (needs a connection)
- Employees with more than one store see a thin strip in the store's color with its name under the nav bar of Recibir, the scanner and Nuevo producto, and Recibir names the store in a pill above its button ("Entra a Centro"; the button reads "Indica la cantidad", then "Recibir 12 uds"), so stock doesn't land in the wrong store. Each store's color is derived from its id, so every device shows the same one
- Before saving, adjustments, counts and receivings show what they do to this store's stock ("Centro · 42 → 39 (−3)"), and warn when a removal is more than the stock on hand; the product row at the top shows the same fresh stock
- Recibir warns when this store already received the product today or yesterday ("Ya se recibieron 20 uds hoy a las 10:30 a.m. (Nadro). Revisa antes de recibir otra vez."; two or more: how many times, the total and the latest), from the product's receivings on the server, so it survives closing the scanner and covers other phones. A warning, not a block: a second lot is normal (`RecentReceiving`)
- Recibir inventario puts the quantity first: a large number with −/+ (hold to repeat) and quick adds +1 / +5 / +10 / +20, then every store's stock in the same card (this store first, the others muted); received by units only (the Cajas option was removed to follow the board)
- Supplier, invoice and unit cost sit together (one piece of paper); the cost starts empty (prices usually change; "Usar" on the "Última compra" chip brings the last one back), and a change shows beside the amount as "▲ $1.40 · 8%", and the "Última compra" chip offers "Usar" to go back to that cost (which also drops any price change); "Sin proveedor" is a choice in the picker; an empty (or cleared) cost shows the previous one as its placeholder ("Anterior 16.50": the supplier's last cost, else the product's average; `ReceivingCost.hint`)
- Tapping Recibir inventario while the supplier and its cost are still loading waits (the button shows its spinner), then saves; if the supplier list fails to load, the section says so and you pick one or type the cost
- Changing the sale price while receiving offers margin chips: "Actual" (the margin at the supplier's last cost, kept at the new cost) pre-selected, then 30 · 40 · 50 %, each showing its price (rounded up to a whole peso, in every screen that offers margin chips); a "Mantener el margen de 60% · $75" button appears on the price card when the cost went up
- Lot and expiry share a section; notes come last. For a product whose latest receiving had an expiry (or that was never received) the section sits right after the quantity, expiry first; otherwise it's at the bottom
- Expiry is picked as month and year (two wheels, no day calendar) and saved as the 1st of that month, so there's time to sell the lot at a discount; it starts empty, and empty means no expiry. A month that has already started warns that the lot saves as expired
- A camera button in the Lote row reads the lot and expiry off the box (VisionKit live text, or exactly from a GS1 DataMatrix when there is one), fills both and closes; it closes as soon as it reads a caducidad, with the lote if read in the same moment (`LotScan.autoAccept`); a lote alone waits for Usar. Boxes with "Lote:"/"Caducidad:" in a header, or no labels at all, and the values inkjet-printed elsewhere: the lote is the number printed with the caducidad, on its line or just above (`LotNumber.unlabeled`, text read in page order by `ReadingOrder`); spaced dot-matrix, 0-for-O months ("0CT", "AG0"), a lote glued to the month and prices that look like dates are handled; device only
- A price changed while receiving goes to every store (and Square POS) when the owner changes it, to the current store when a manager does; a note under Nuevo precio says which. The receiving saves straight from the button, no review step
- Productos with no matches shows the board's card (`NoResults`): "Sin resultados para «…»", or "Nada con estos filtros" without a search; Quitar filtros clears the search and every filter, Dar de alta (owner and manager) opens Nuevo producto. It waits for the search to finish, and "N más fuera de X · Ver" sits above it
- Editar Precio, and the price in Editar producto, have no switches: a price always goes to Square POS, and to every store when the owner saves; a manager changes their own store only (the API refuses more), as does anyone for a product sold at one store. The note under the price mentions Square POS only for products that are in Square
- Money fields show a ⊗ while editing to empty them; an applied margin chip can be released with the ⊗ next to the margin, keeping the price as a manual price
- Both inventory forms have one full-width button at the bottom that is always enabled; a tap with something missing focuses the first problem field, shows the message under it and shakes it (not with Reduce Motion), and the line above the button says what's missing ("Falta cantidad y costo")
- Lot expiry shows in words and an icon, not just color ("2 vencidos", "1 por vencer"; caution from 90 days)
- Nuevo producto: photo beside a wrapping name (counter from 28 characters; Square POS and receipts show ~32), then Precio (cost → margin chips → price; the price follows the cost while a chip is picked), Identificación (SKU, barcode with a scan button), Inventario inicial (supplier, caducidad and lote, with the lot camera, only with a quantity; uses the cost from Precio; also shown from the scanner's Contar, not Recibir), Disponibilidad and Descripción. A cost without a quantity is allowed (it only suggests the price)
- Nuevo producto, Información del producto (owner, any non-medication category): the category's fields from the board (marca, color swatches, tamaño, piezas, contenido…, by category/subcategory) plus Agregar atributo with key chips. Marca goes with the create; medida/estéril/piezas and the attributes are saved right after it (reported, not lost, if that fails; not saved when the create is queued offline).
- Nuevo producto categories: the Categoría and Subcategoría menus end with "Nueva categoría" / "Nueva subcategoría" for the owner (the server only lets owners create them; shared `NewCategorySheet`, POST /products/categories); the new one is picked, and a subcategory under Medicamentos opens the medication card.
- After creating, the button shows a checkmark and the sheet closes; an alert appears only when there's something to read (offline queue, photo not uploaded, Square POS not reached)
- Switching store returns the other tabs to their first screen, so nothing from the previous store or role stays open
- Receiving and adjustment history (product activity and global history), for the current store only
- Inventario tab (owner/manager; board `Inventario`): Recibir, Contar, Ajustar o merma (product first), Traspasar and Abrir caja; Pendiente (shipments to receive, products to send, Conteo general); Hoy (units in, and losses and adjustments); the last 3 movements of 7 days
- Abrir caja (board `AbrirCaja`): turns boxes into sueltos, with the stock and expiry before and after. An expired first box is blocked until it's written off. After a lost answer, even in a later visit, it asks whether the box opened (check Movimientos) before it can be sent again. Lists the boxes that sales opened in 7 days After opening it returns to the list, with a card that says how many sueltas there are now.
- A suelto at 0 with boxes at its store isn't out of stock: the list, the quick view and the detail say "Sin piezas · 5 cajas", and the detail opens Abrir caja on its box. Alertas and Por pedir list the box, not the suelto (needs the server's `boxesAvailable`).
- Sueltos (Inventario → Abrir caja → Vínculos, owner/manager; board `Sueltos`): the store's boxes with their suelto, pieces per box and stock, with a search. A sheet links, edits or unlinks; each product is typed or scanned. Pieces per box are the same at every store, so changing them warns first, and a suelto that opens back into its box can't be saved
- Traspasar (Inventario, owner/manager; board `Traspasar`): send a list of products to another store ("Escanear productos" keeps the camera open and comes back to it after each one; each pick or scan opens a sheet with the product, this store's stock and expiry dates, and a −/+ quantity up to the stock; the newest is on top, a re-pick edits its quantity, and each row has its own −/+) in one shipment, all or nothing (FIFO: the oldest lots leave first and keep their cost, received date and expiry at the other store); by default the other store gets the stock at once, or "Confirmar al llegar" leaves it in transit until that store receives it in "Por recibir" (one count per product; a shortfall comes off the last lot); a manager without access to the other store always sends with "Confirmar al llegar"; quantities are checked against this store's stock before sending, and errors name the product; the list stays on the phone (per employee and store) until it's sent or cleared with "Vaciar lista", its stock refreshes when it loads (POST /transfers/stock) with a note naming what changed, and changing a list after a send that may have gone through warns that it could arrive twice; while sending, the bar says what is going where ("Enviando 3 productos · 24 unidades a Oriente…") The heading names both stores. Each product shows its expiry warnings; one whose first lot is expired stays in the list and isn't sent. A sheet confirms what goes, and a card says how the send went. The quantity sheet shows both stores' stock.
- Traspaso en camino warns about what arrives (`ShipmentExpiry`): a lot that expired on the way is counted in but kept off the shelf and written off as merma; one that expires within 60 days goes at the front.
- Para traspasar (from Traspasar): what the server suggests sending, with expiry notes; the chosen products go into the list. A shipment on its way opens En camino, where what arrived is counted and missing units are confirmed; the owner can retry Square
- Conteo general (Inventario → Pendiente; the owner starts and ends it, a manager sees it while it's open): a store-wide recount that corrects the stock. Its result lists what was missing and extra, with the cost; the owner ends it there and chooses whether the differences go to the profit (on the day it ends) or only correct the stock. The choice can be changed later, and past counts are listed. While it's open, every count at the store (scanner Contar shows "Conteo general en curso", and the detail screen's Corrección de Conteo) is saved as Conteo general, including a count that matches the stock, so the product counts as counted. "Ver no contados" lists products still showing stock that nobody counted (largest value first) with "Poner en 0" per row and "Poner todos en 0" after a confirmation (`3 productos · 8 unidades · $80.00`). Units and Valor de inventario change; P&L, Ganancia neta and the loss report don't (`StockCountSession`, `CountSave`, `UncountedSummary`). Recibir on a product the open count hasn't counted warns to count it first, since "Poner en 0" would zero the received units too (`ReceiveCountWarning`). A product whose stock went up during the count (a receiving, a return, an opened box, a transfer, Encontrado) reads "Entró existencia durante el conteo · 12 nov" in No contados; "Poner todos en 0" leaves it out and says so in its confirmation, the server skips it too (`RECEIVED_DURING_COUNT`, reported as skipped), and only its own "Poner en 0" zeroes it (`includeReceived`, `ZeroAll`)
- Caducidad (Vence) is picked as month + year on wheels in a bottom sheet (Listo, Quitar caducidad), so they're never cut off below a lot row; an empty one opens a year out (`MonthYear.openingValue`). Same in Conteo, Recibir and Nuevo producto
- Counting (Corrección de Conteo and Conteo general) uses the receiving stepper, starting at the current stock. In a Conteo general: "Sin cambios: hay N" saves in one tap; "Ya contado en este conteo: 10 · 5 nov, Fredy" shows when the product was already counted (counts span days); and "Lotes y caducidad" pre-fills the product's current lots (caducidad required, lote optional, camera scan or "Escanear caja"). Changing the count, or adding/removing a lot, spreads the count over the lots (one lot takes it all, several split it evenly; a lot edited by hand keeps its quantity and the others share the rest) and each lot has its own ± stepper. Lots may cover less than the count ("N sin lote"), never more; untouched pre-filled lots aren't sent; a lot left at 0 units is ignored. Razón and Notas are saved with the count (API `feature/stock-count-notes`), and every Conteo general write names the store shown (`CountLots`, `LotSplit`, `CurrentLot`, `CountedEntry`)
- Square sync status on each receiving and adjustment; the owner can retry a failed sync from product activity or global history
- Movimientos (owner, manager; Inventario → Movimientos): the store's receivings and adjustments of Hoy, 7 or 30 días, by day with what came in and went out. Receivings by one person from one supplier with less than 30 minutes between products are one row that opens in place, and so are a transfer's products (`StoreMovements`). Search by product, supplier, person or note; filter by kind; the owner can retry what didn't reach Square. A product's own list is Producto → Ver todo (`MovementList`).
- Corregir costo (owner): a receiving saved with the wrong unit cost is fixed from Producto → Movimientos → Recepciones. The sheet shows the current cost next to the new one ("$30.00 → $26.71") and then Revisar cambios lists what it would change (past sales and profit, losses, the supplier's cost, the margin) before saving. The API recosts the receiving, its lot, past sales and losses from it, and the supplier's current cost when it's that supplier's latest receiving. If units already moved on (transferred, opened as sueltos, sold and returned), it refuses, and the sheet shows the API's message as-is. It isn't queued offline

### Products
- Lot expiry (owner / manager): each lot in a product's Lotes has "Agregar caducidad" / "Editar caducidad" (month and year, or clear it). Needs farmacia-ops' `PATCH /inventory/lots/:batchId`.
- Productos follows the design board (no chip bar, no Tarjetas/Lista toggle): one search field with a filter icon (badge = filters on), active filters as dark pills with ×, and a start screen with Recientes, "Explorar por categoría" (counts from `GET /products/facets`) and Ver todo. Rows show the product photo (letter tile when there is none), the base name with tag chips when the name was built from the captured fields (`ProductRowTags`; a migrated or typed name stays whole; the detail also splits a medicine's generated name and shows its laboratory), the barcode with its last 5 digits bold and "<store> N uds"; with a state chosen they show the state's headline and context line. The Filtros sheet (Vencidos is the expiring list narrowed on the phone to products with an expired lot; attribute chips such as Color or Forma from the facets, sent as repeated `attr`) picks one state (counts), a category and, for owner/manager, a supplier. A row opens a quick sheet (medium/large) with ‹ n de N › through the list, stock per store and Precio / Costo / Margen; "Abrir producto completo" opens the detail. "Ordenar por" (Ver todo, and with a category or supplier) sorts the whole list on the server by stock or price (`GET /products?sort=`); search and state filters keep the server's order.
- The on-device product cache (used by the barcode scanner) stays current with a delta sync (`GET /products/sync`): opening Productos fetches only what changed since the last sync; the full catalog is downloaded on the first sync at a store and then once a week per store. Each store has its own cache file, so switching back only syncs what changed, and a response that arrives after a switch is never saved to the other store. Logout and session expiry keep the caches (no costs in them); a store not opened for 30 days is erased, and deactivating the device erases all of them
- Products carry their barcode (`gtin`, Square's GTIN field), shown in product detail
- Product detail follows the board (`Main`): the stock number is red at zero, the sales line amber after 30 days without a sale, each lot shows ▲/▼ cost against the lot before it; name with `barcode · SKU`; Inventario for the current store (AQUÍ) with the other stores; Precio and Costo (latest supplier cost, `UnitCost`) with edit pencils, margin in percent and pesos (`PriceMargin`) and "N proveedores · ver precios"; Lotes (FIFO) with shelf age in words (`AgingSentence`), each lot expanding to what came in and went out (`LotFlow`) and its actions (caducidad, Corregir costo, Merma on the next-out lot, Ver detalle); Actividad with Ver todo; Detalles; the store named above Ajustar and Recibir inventario sit in a bottom bar. Dates and timestamps use one format (`DisplayDate`), money one (`$220.00`, the currency code once per block); textual green is the accessible `#0F7B3F` app-wide (`Tone.positive`). Inventario shows how the product sells, with the same rate as Alertas ("Vende ~1 al día · última venta hace 2 días", `StockAlert.salesLine` from the API's `stockAlert.rate`; no dead-stock caution — Lotes flags old stock). The costs and suppliers sheet hides the cutover's "Migrated from cutover <id>" supplier note (`SupplierNote`); the aging bar's segments always fit its width (`BarSegments`)
- "Mismo precio desde oct 2025 · el costo subió 12% desde entonces" (`StalePrice`): in the detail's price card when the price is 6 months old or more and the cost went up. Revisar opens Editar precio. Never with the low-margin warning; needs the server's `priceSince`
- Costos y proveedores (owner, manager, accountant; from the product detail; board `Proveedores`, `SupplierPrices`): the product's suppliers from cheapest to dearest, with each one's margin, difference with the cheapest and cost history. Costs of 6 months or more and margins under 20% are amber. Owner and manager can mark the preferred supplier by hand (it stays after receiving from another) and add a supplier with its price without receiving (`SupplierQuote`).
- Choosing a supplier (receiving, the scanner's "¿De quién recibes?", new product, Agregar proveedor; `SupplierList`, `SupplierOrder`): the ones pinned on this phone (swipe to pin, drag to move), the 5 with the most receivings at the store in 90 days, then all A to Z; search ignores accents.
- Editar precio (board `Precio`): current vs new price, costo vigente and current margin, cents typed from the right like Nuevo producto (the keyboard bar adds a 00 key on money fields), and a warning when the new price is under cost or 3× off the current one
- Scanning a barcode finds the product by SKU, its barcode, or one of its extra or retired codes (S38), whether saved as the 13 digits on the box or the 14-digit form the iPhone sometimes reads (`03664798067460` = `3664798067460`, `BarcodeLookup.codeVariants`/`matches`), offline from the on-device cache too. The scanner reads product barcodes only, not QR codes, so a QR printed next to the barcode is never read instead (the Vision scanner: EAN-13/EAN-8/UPC-E/Code 128/Code 39 with check digits and 2-frame confirmation, so no Code 93 or ITF-14; see Barcode scanner benchmark). A torch button under the scan box lights a dim counter or shelf
- The scanner has three modes, fixed by where it opens (no switch on screen): Productos › scan is Consultar; Inventario › Recibir and Inventario › Contar (owners and managers) open it in that mode. Consultar: Consultar opens the product (a product created from an unknown code opens too); Recibir and Contar open its receive form or Corrección de Conteo in place, then reopen the scanner for the next item with the last save in a strip (`✓ Aspirina 500mg · +20 uds` / `12 → 10 (−2)`; tap it to open the product). Scanning the same product again right after shows a reminder. A count that matches the stock closes as "Sin cambios". Each count saves at once, since the API works out the change from its own stock when it saves (`ScanMode`, `ScanNext`, `RecentScanSave`). Recibir has "Recibiendo de": the delivery's supplier, preselected in every receive form of the run (over the product's preferred one; "Sin proveedor" means none for the run) until the scanner closes (`RunSupplier`, `PreferredSupplier.pick`). An unknown code in Recibir opens Nuevo producto, then the receive form with the cost typed there already in (only the quantity is left), then the scanner (`ScanNext.receive(cost:)`, `ReceivingCost.prefill`)
- Nuevo Producto has a "Código de barras" field (8, 12, 13 or 14 digits, sent to Square as the item's barcode); a scan that finds nothing fills it with the 13 digits on the box and leaves the SKU for the server to generate
- Without a connection, or on Wi-Fi with no internet, receipts, counts and adjustments wait on the phone and are sent by themselves once the server answers; the open screen then reloads
- Catalog sync dock above the tab bar on Productos: download progress, offline (with the catalog's age), or failed with Reintentar; nothing when up to date. Recientes are fetched by id, so they show before the catalog download ends
- Catalog counts (stock chips, synced, stock alerts) come from the server for every role; a cashier's have no low-margin count, since it's worked out from cost
- Productos is search-first (`ProductsScreen`): the search field and scanner on top, then chips with counts (Sin Stock, Stock Bajo, Por Vencer, Pausados, plus Sin venta en 90 días and Margen Bajo for owners and managers, and Archivados for the owner), each opening its short server list; with no search and no chip, the 10 products opened most recently on this phone (`RecentProducts`, from the cache, so offline too). "Ver todo" opens the full catalog with its sort and cards/list switch; search and chip lists keep the server's order (search is ranked; Sin Stock is most recent stock-out first). Typing 4 or more digits also finds products by the end of their barcode, listed first (farmacia-ops f36e86d), for boxes that won't scan; search needs the network. Counts show "—" until they load (Superseded in layout by the board version above; the search and the chip counts logic stay.)
- Stock badges follow the API's per-product alert (`StockAlert`, docs/stock-alerts-design.md): only regular sellers alert ("Agotado" red, "Bajo" amber); a slow mover at 0 is a gray "Agotado"; "Agotado hace 3 días" when the API knows since when; "Pausado · Proveedor sin surtido" for a product paused at this store. A server without alerts falls back to the fixed cutoffs (0, 1–9). Filter chip, margin and lot-age colors follow what they mean (`StockLevel`, `ProductFilter.tone`, `BatchAge.tone` in FarmaciaKit)
- Ajustar inventario (board `Ajustar`) is one sheet, not a menu: Sacar (Vencido, Dañado, Robo, Otro with a required note), Agregar (devolución, encontrado) or Contar; quick +1/+2/+5 and "Todo"/"Vencidas" chips; the bottom button says what is missing or what will be saved. Taking out more than the system has is blocked (count instead).
- Pausar / Reanudar (owners and managers) at the bottom of the product detail: a reason, an optional note, and the replacement for "Reemplazado por equivalente" (`PauseForm`). A paused product stops alerting at this store and resumes by itself when the store receives it
- Editar producto (owner only, "Editar" in the product's toolbar; other roles keep "Editar precio"; S38, tasks/editar-producto-epic.md): name (the wand beside Nombre fills it in), categoría and subcategoría from `GET /products/categories` (`CategoryTree`), with "+ Nueva categoría" / "+ Nueva subcategoría" in the pickers (`POST /products/categories`; "Ya existe esa categoría" and other refusals in the API's Spanish), SKU and description. "Códigos de barras" (`GET/PUT /products/:id/barcodes`, `BarcodeEditDraft`): principal / adicional / ya no llega with their "Desde" day (the store's clock); a row opens Hacer principal, Ya no llega, Quitar ("Es el único código…" on the only one); "Agregar código · nueva presentación" takes a typed or scanned code (8, 12, 13 or 14 digits, 0 + 13 → 13), checks it with the scan's exact search, and says "No está en el catálogo…" with "Es la nueva presentación" (on: it becomes principal and the old one "ya no llega"), or that it's another product's, with its stock per store and when it was created (`TakenCode`) with "Revisar fusión". The codes are PUT on Guardar only when they changed. `PATCH /products/:id` gets only what changed, `''` to clear, never null (`ProductEditDraft`); a SKU already in use reads "Ese SKU ya es de «…»." by the API's `SKU_TAKEN` code, other refusals show the API's Spanish. Precio opens Editar precio, Pausar venta opens Pausar, costo is read-only. "Fusionar productos" (S38 slice 4, `MergeProductsSheet`, `MergeSummary`): from "Revisar fusión" on a taken code or a row in Editar with a product picker; this product stays and the other is archived. The sheet shows what moves first (`GET /products/:other/merge-preview?into=`: codes, stock per store before and after, movements, supplier costs, and that its Square item is archived), says "No se puede deshacer.", and "Fusionar" posts `POST /products/:other/merge`. Refusals (units differ, open transfer or count, archived, "se vende solo en…") show the API's Spanish; a Square failure offers Reintentar. Afterwards the merged product leaves the list and cache and the toast reads "Productos fusionados · N uds pasaron a este", with no Deshacer. For a product that isn't a medication, "Información del producto" (S38 slice 5, `ProductInfo`, `ProductNameParts`): marca (a laboratory typed; the server matches an existing one ignoring case, and an emptied field clears it), medida, estéril (Sí / No chips) and piezas (typed, with 1–4 quick picks; "Las piezas deben ser un número entero mayor que cero"), in a collapsible card whose header shows "FALTA 1" / "FALTAN n" for the empty marca, medida and piezas (S38 slice 6a), and a Completo / Por partes name switch: in Por partes the base name starts from the current name (if none was typed yet) and the owner edits it and picks which of marca, medida, estéril and piezas go in the name; the screen previews "Así se ve" in the server's order (base, marca, medida, Estéril, c/piezas) and the server's name wins after saving; the PATCH never sends `name` in Por partes, and going back to Completo sends `nameMode: WHOLE` with the name. Medications keep the whole name and "Usar nombre generado". For a medication, "Información del medicamento" (S38 slice 6b, `ProductEditDraft.MedicationFields`): Presentación (the manual one; empty means automatic: the field shows the derived one as a placeholder when there was no manual one, and `presentation: ''` brings the derived one back), "Requiere receta" and "Controlado" toggles, sent only when changed; the shared definition (principio activo, forma, vía) is not edited. A non-medication refused with `NOT_A_MEDICATION` reads Editar's Spanish by the code. For a product that isn't a medication, "Otros atributos" (S38 slice 6c, `AttributeEditDraft`): free name / valor rows from the detail GET's `attributes`, a ✕ to quit one, "Agregar atributo" and up to 4 suggestion chips ("+ Color") from `GET /products/attribute-keys` (the category's template first; `categoryId` sent only when the product has one) minus the names already there; checked before Guardar (name 1–40 and value 1–200 letters, trimmed, no name twice ignoring case, at most 20; a blank row is left out) and PUT whole (`PUT /products/:id/attributes`) on Guardar only when they changed, after the PATCH and the codes; refusals (`ATTRIBUTE_INVALID`, `ATTRIBUTE_KEY_DUPLICATE` naming the attribute, `ATTRIBUTE_LIMIT`, `PRODUCT_ARCHIVED`) read Editar's Spanish by the code. Saving re-fetches the product into the detail, the list and the cache. "Agregar información de medicamento" (7a, a product with no medication definition): a sheet to search an existing definition (`GET /products/medication-definitions?q=`, debounced) or "Crear uno nuevo" (forma, vía from `GET /products/medication-options`, concentración, principios activos suggested from `GET /products/active-ingredients` by name or alias ignoring case and accents), a confirm, then `POST /products/:id/medication`; name and category stay. A medication gets "Quitar información de medicamento" (confirm, `DELETE /products/:id/medication`; receta and controlado are cleared, the shared definition stays). Both wait until typed edits are saved, close Editar, re-fetch and toast; ALREADY_A_MEDICATION / NOT_A_MEDICATION count as done (`MedicationLinkDraft`, `MedicationLink`). REDESIGN (2026-12-09): full screen on Nuevo producto's cards (Cancelar pill that asks before discarding, ink "Guardar cambios" bar). Nombre has a wand that fills the generated name as a preview (medicine: the server's `generatedName` until the card is edited, then a local copy of its rule; others: `GeneratedName.product`); Completo/Por partes and the link/unlink buttons are gone. Información del medicamento is loaded from the product (definition, manual presentación, laboratorio, marcas) and editable: changing principios/forma/vía affects ONLY this product — `POST /products/medication-definitions/match`, then POST (first definition) or PUT (relink) `/products/:id/medication`; an exact match shows "Ya existe: … · usado en N productos" with "Usar el existente". Non-medicines get the Información del producto card loaded with their data. Precio is editable (Editar precio's rules), Costo is read-only; Sucursales y Square is read-only; saves run fields → price → codes → medication → attributes → presentación → marcas and a partial failure says what saved (`EditProductSave`).
- Archivar producto (owner, at the bottom of Editar, after a confirm sheet): refused while any store has stock, and the sheet then lists the stock per store (`GET /products/:id/stock`, `ArchiveText`) with "Contar existencias" (Editar closes and the product's Corrección de Conteo opens); an archived product leaves the list, the recents and the phone's cache, the screen goes back to Productos, and a toast reads "«…» archivado · Puedes desarchivarlo en Productos › Archivados". Productos has an owner-only "Archivados" chip (`GET /products?filter=archived`) whose rows offer "Desarchivar"; the product returns with the next sync
- Alertas (board `Alertas`): Por atender (Faltan, Vencidos y por vencer, Margen bajo), Dinero detenido and Pausados, each opening its list and each product its detail. Dinero detenido is stock with no sale in 90 days or more, by time without a sale (180 days or more, 90 to 179, none on record), with the server's totals. Rows at 0 are hidden; a section that can't load says so (`AlertsOverview`), so "Todo en orden" only shows when everything loaded empty. Faltan and Pausados are the server's ranked lists (`AlertList`, `filter=outAlert|lowAlert|paused`), only regular sellers, most lost sales first, paged. Vencidos (`ExpiryAlerts`) splits lots by calendar day, 90 days ahead like Productos. Dinero detenido (`StalledMoney`) builds its Spanish text from the server's action codes. A cashier sees no costs, Margen bajo or Dinero detenido
- Alertas → Vencidos y por vencer (`ExpiryAlerts`): sections by what to do, from the month printed on the box, not a count of days: **Retirar** (the printed month has begun, or before), **Última oportunidad** (next month: ask the supplier to take it back, or 30–50% off) and **Vender pronto** (two or three months ahead: 15–20% off only what won't sell in time). Rows say "vence en enero", most money first within a month. Every screen words a lot's expiry the same way, by its month (`Expiry.when`); bills keep their exact day.
- Alertas, owner and manager: **Por pedir** (`PurchaseNeeds`, `GET /inventory/purchase-needs`) takes the place of Faltan: how much to order of each product, for this store and the ones it buys for, or what the receiving store sends; search, supplier, chips and order; the supplier's cost and the order total when the server sends them (products with no known cost are counted, not added as free); a row opens the quick sheet. **Sugerencias para pausar** (`PauseReview`, `GET /inventory/pause-suggestions`): 50 a page, pause or discard several, an equivalent one by one with its replacement filled in. Nothing is paused without confirming.
- Lot age colors, the 0–30d / 31–90d / 90+d counts and the aging chart use the API's aging buckets
- Lotes FIFO lists lots in the order they sell (oldest first, "Sale siguiente" on the next one); the lot detail is in Spanish, with stock left as a progress bar, movements newest first and a retry on load errors
- Product photo (camera or library): square crop → background removal → preview; the crop screen opens on the first try
- In Nuevo producto, the photo also names the product: an empty Nombre is filled, a typed one gets a chip ("Sugerencia: X · Usar"), and an empty Descripción gets the presentation ("100 ml", "30 tabletas"). Apple Intelligence reads the photo itself where the phone has it (iOS 27, e.g. iPhone 15 Pro); otherwise Vision uses the label's biggest text, then the object and its color ("Caja blanca", "Lentes de sol negros"), from a short Spanish list of what a pharmacy stocks (`PhotoNameSuggestion`, `LabelName`, `Presentation`, `ObjectName`, `ColorName` in FarmaciaKit)

### Gastos
- Por pagar (S21): paying a due bill or payroll week books it through the pay sheet; if the server refuses (someone else already paid it, or the person was paid for an overlapping period) the sheet shows why in Spanish and nothing is shown as paid; a payment split across stores that was partly booked says so, and retrying doesn't book it twice (`PayError` in FarmaciaKit)
- Nuevo gasto (S22, the "+" on Gastos): pick a type, then the amount, paid or owed, the date, and the month it counts in (the date's month, 3 before or 2 after). Owners and accountants can book it to "General del negocio" and make it repeat ("Se repite" creates the Recurrentes rule first, then books the payment as that rule's occurrence). An owed one-off can get a reminder (default 1 día antes, 9:00). "La última vez" fills an empty amount, vendor and description from the last expense of that type. Nómina reads the person's closed week from Square shifts: the owner pays every store the person worked (split by store), a manager or accountant pays only this store's share; a fixed salary is one week's pay booked at the person's home store; a week already in Por pagar is marked paid there instead of booked twice. Offline, a plain expense is queued ("Guardar en el teléfono"); payroll and Se repite need a connection (`ExpenseDraft`, `PayrollEntry`, `RepeatPlan`, `LastExpense` in FarmaciaKit)
- Gastos and Movimientos have a store selector for people with more than one store: it shows another store's numbers read only, without switching the app.
- Gastos, months: a bill due after the month still counts its share of it: "Falta pagar del mes" shows it with its due date, and Inicio says "Diciembre lleva ~$139 de Luz (CFE), que vence el 27 feb" instead of "Faltan por pagar". Tapping an expense (not payroll) opens "Editar gasto": its name, amount, date, the months it counts in, and paid if it was owed. The owner and the accountant can delete it; a recurring bill then goes back to Por pagar. A payroll row recorded as owed can be marked paid.
- Gastos, payroll: a week's row opens "Pagos de nómina", one line per person (names from Square). Each opens "Editar pago" to correct the amount or the day, or to delete it (owner and accountant; a manager only marks payroll as paid), which lets that person's week be paid again from Gastos. The person and the week can't change. What's still owed can be marked paid together.
- Gastos recurrentes (S23, the "Recurrentes" pill on Gastos or the "Agrega tus gastos fijos" card): the store's recurring rules with their schedule, reminder, amount (fixed; "~" estimate of the last 3 receipts for Varía; "De Square" for payroll) and next due date, overdue first and paused last, plus "≈ $X al mes" per section. Owners and accountants also see "Generales del negocio" and open the editor: create (blank or a quick pick: Renta, Luz (CFE), Agua, Internet, Gas, Nómina), change, pause/resume (a paused rule leaves Por pagar and auto-pay) or delete (its paid expenses stay). Schedules: Semanal (weekday), Quincenal (every 2 weeks from "Primer pago"), Mensual (day 1–31), Cada 2 meses and Anual ("Próximo pago" picks the months); a schedule change warns when it drops overdue dates from Por pagar. The payroll rule's editor sets each person's pay mode (por horas / sueldo fijo, its amount and home store); those settings are per person for every store. Managers read the list only. No offline writes: without a connection everything that changes a rule is disabled (`RecurrentesList`, `RecurringDraft`, `RecurringSchedule`, `PayrollStaff` in FarmaciaKit) A bill every 2 months or yearly can count in the months before it's due or, with "A los meses del recibo, con el del pago", in the months ending with the one it's due.
- Nómina (S24, Más › Nómina, or "Revisar turnos" in the payroll pay sheet, which opens on that person and week): owner, manager and accountant see who is clocked in now ("En turno ahora", as of the last load) and one person's Square shifts for a week (lunes a domingo), a month or a date range, with what each shift costs and the total (the sum of the rows shown). Managers and accountants see only the session store; the owner can switch to "Todas" for the split by store and sees a note when the person also worked at the other store. Fixed salaries show the week's salary instead of hours × rate (owner and accountant); a person switched off in Recurrentes says so; no Square rate says where to set it. Owner and manager can fix a shift's entrada or salida (store clock; a salida before the entrada is the next day), add the salida to an open shift, or delete a shift clocked in by mistake; the accountant reads only. Shift edits need a connection and are never queued; offline the screen shows what this session already loaded, kept in memory only (`NominaTeam`, `NominaPeriod`, `NominaSummary`, `ShiftEdit`, `NominaCache` in FarmaciaKit)
- Yastás (Más › Dinero, every role): the store's balance with a warning below zero, withdrawals, top-ups and transfers between stores (not the cashier), the owner's one-time opening balance, movements by day, and the commissions Yastás reports (not the cashier). It needs a connection, and sending a form again after a lost answer doesn't book it twice.

### Reports
- Más (board `Mas`, `MoreMenu`): who is signed in, then Gastos, Nómina, Reportes, Empleados and Ajustes by role, with badges for the current store: bills due or overdue, people on shift, employees without a PIN.
- Empleados (board `Empleados`, owner only, `EmployeeRoster`): each person with their role per store and last sign-in, who still needs a PIN, and what each role can do. The owner sets 4-digit PINs, changes a role in one store, gives or removes a store, deactivates and reactivates (choosing the store they come back to), and sets the password an owner or encargado needs to activate phones; access changes are confirmed first. Each owner or encargado changes their own password in Ajustes
- Tour before activation (`AppTour`, `AppTourView`): four pages of sample data (today's numbers, products, expiring lots, inventory). It opens once by itself and again from "Ver cómo funciona" on the activation screen. It makes no request, and nothing in it is a store's data.
- Activating a phone and entering the PIN (board `Activar`, `ActivationForm`, `SignInFailure`): the button stays above the keyboard, and a refusal shows in place with who can fix it
- A first load shows grey blocks shaped like the content (`SkeletonCard`), so nothing moves when it arrives
- Ajustes (board `Ajustes`, `StockRules`): the store's rules — days of stock to cover, days without sales before suggesting a pause, sales window, low-margin limit — which the owner changes and the manager reads; who receives from the suppliers; this phone and the session. The low-margin limit also applies in the product detail.
- Bienvenida (board `Bienvenida`, `Welcome`): the first time each person signs in on a phone, what their role can do and who does the rest; the owner also sees what the store still needs.
- Avisos (board `Widget`, `PaymentReminders`): local notifications at 9:00 a.m. store time for recurring bills and payroll — the reminder each rule asks for, plus one the day after an unpaid due date. They follow the last person who signed in (owner: both stores; cashier: none), hide amounts unless turned on, and open Gastos.
- Widget "Por pagar" (`FarmaciaWidget`, `DueWidget`): what's due in the next 7 days on the home and lock screens. It shows what the app last read and says when; the owner picks the store in Ajustes › Avisos y widget. Payroll never shows its amount, and a cashier's sign-in empties it.
- Reportes (board `Reportes`, `ReportMenu`): each report with its main figure for the current store, and where the four removed reports went.
- Scanning a code that isn't in the catalog (`UnknownCode`): a card over the camera with the code; owner and manager can create the product with it, a cashier is told to ask. Without connection it says the code couldn't be looked up.
- Resultados (Inicio and Reportes; board `Resultados`): what each store sold, what it cost and what it leaves, by day, week, month, year or "Otras fechas". Comparar puts the stores side by side; "En pocas palabras" reads the figures in sentences (`StoreResult`, `ResultsReading`). Owner and accountant see expenses, Todo el negocio and, for a month, Falta pagar (never subtracted, `PendingBills`); a manager sees their store's goods only
- Behind each line (board `ResultadosDetalle`, `ResultDetail`): sales and cost by category or product, profit by product (highest or lowest margin) or day, merma by type or product, expenses by type or month. It says how the list adds up to the line, and only when it does. Merma's detail is for owner and manager; a type opens its movements when the period starts within 30 days, and profit links to the low margin list in Alertas
- Valor del inventario (Inicio and Reportes; board `Valuacion`, `StockValue`): what the stock on the shelves cost today, what is expired or expires within 90 days, how long it has been there and the five products worth most. Opens on the current store; the accountant switches between their stores and only the owner can see them together, with what is in transit
- Recepciones (owner/manager; Inicio and Reportes; board `Recepciones`, `Purchases`): what arrived from suppliers and what it cost, by supplier or by product, with the dates of Resultados (`ReportDatesBar`). The owner switches between stores and "Las dos"; a manager sees their store. "y N productos más" opens the whole list; products open only for the current store.
- Horas pico (owner/manager; Inicio and Reportes; board `HorasPico`, `BusyHours`): tapping an hour shows its orders and its share of the day; orders charged per weekday × hour at the current store, over 30 días to 2 años (opens on 90 días). The three busiest hours with their orders (equal counts list Monday-first), then the grid in five tones, in the API's time zone ("Hora de Ciudad de México"); VoiceOver reads each hour's orders.
- Merma is losses less the stock that came back (Encontrado, a count corrected up); its detail shows both

### Design system
- The rules and shared pieces for any screen: `docs/design/design-language.md`
- Status colors come from meaning (`Tone`: positive/caution/critical/info/neutral) across Productos, Lotes, Gastos,
  Empleados, Nómina, aging risk (Alto and Crítico both red) and gain/loss figures; empty and error screens use the standard iOS layout with a retry where loading can fail
- Blue only means selected (tab bar, checkmarks); actions, links and toolbar icons are ink, and a switch that is on is green. An amount on its own is in SF Mono; text with numbers in it keeps the text font.
- The app is declared as Spanish, so dates and iOS's own buttons are in Spanish on any phone.

### Employee Management (Owner only)
- Add/edit employees
- Assign locations
- Reset PINs
- View activity

## Configuration

Edit `AppConfiguration.swift` to change:
- API base URL per environment
- Session duration
- PIN configuration
- Keychain service name

## Backend API

This app connects to the Farmacia NestJS backend:
- **Repository**: https://github.com/frh3ddy/farmacia-ops
- **Documentation**: query the farmacia-ops graphify knowledge graph (`graphify-out/`) for current endpoint contracts and domain model — the old hand-written `API_CONTRACTS.md`/`CONTEXT.md` were removed for having drifted stale.

## Development

### Building
```bash
# Open in Xcode
open FarmaciaApp.xcodeproj

# Or build from command line
xcodebuild -scheme FarmaciaApp -destination 'platform=iOS Simulator,name=iPhone 15'
```

### Dev and production side by side
The two builds are separate apps, so both can be installed on the same phone:

| | Debug | Release |
|---|---|---|
| Name on home screen | Farmacia Dev (amber **DEV** icon) | Farmacia |
| Bundle ID | `com.farmacia.ios.dev` | `com.farmacia.ios` |
| API | local (`AppConfiguration` `.development`) | production |
| Install on iPhone | `scripts/dev-build-install.sh` (or Run in Xcode) | `scripts/release-build-install.sh` |

Each keeps its own Keychain entries, so each app is activated once against its own server.
Both scripts install on the first connected (or Wi-Fi paired) iPhone; the dev script warns if the local API isn't reachable and keeps `build/dev` between runs for faster rebuilds.
On a free Apple account, the two count as 2 of the 3 sideloaded apps a device allows.

**Profile renewal**: a free account's signing profile lasts 7 days, after which the app stops opening.
- `scripts/install-renew-agent.sh` (run once) schedules `scripts/renew-profile.sh` daily at 9:00. When the release profile has under 48h left, it reinstalls the release on both iPhones and posts a Mac notification.
- If a phone fails (locked, or off this Wi-Fi), an alert says how long the app has left. Retry with `scripts/renew-profile.sh`, or let the next day's run try again.
- Xcode reuses a profile that is still valid, so the script first sets it aside (in `~/Library/Developer/Xcode/profile-backup-farmacia`, put back if no new one comes). It warns every day while Xcode is signed out, and when no newer profile came. A phone it couldn't reach is tried again every day. Test: `scripts/renew-profile-test.sh`.
- Xcode sometimes loses the account's saved sign-in ("missing Xcode-Username" in the build log; cause unknown). The daily check only sees whether an account is listed, not whether it works, so that shows as a failed build. Sign in again and run `FORCE=1 scripts/renew-profile.sh` right after. Quit and reopen Xcode before signing in: until then the new sign-in may not be saved.
- The log is `~/Library/Logs/farmacia-renew.log`.
- The Mac must be awake and signed in to the Apple ID in Xcode.
- The Debug app isn't renewed; reinstall it with `scripts/dev-build-install.sh`.
Brand art (icon, logo lockups) comes from `scripts/brand/render-brand.swift`; see `docs/brand-guidelines.md`.

### Testing
```bash
cd FarmaciaKit && swift test   # every rule, on the Mac, no simulator
```

Lint (`.swiftlint.yml`, bug-type rules only): `swiftlint lint --strict`.

### Barcode scanner benchmark

Every scan button opens `ProductBarcodeScanner`: the Vision scanner, in Release too since
the 2026-11-19 device bench, which it passed (`tasks/barcode-scanner-epic.md`). Debug
builds can still switch to the old CodeScanner as the baseline. The scanner uses:

- a fixed startup zoom sized to the lens's minimum focus distance;
- a centered scan box as the region of interest;
- EAN-13, EAN-8, UPC-E, Code 128 and Code 39 only (no QR);
- GS1 check digits;
- a code read in 2 of the last 10 frames, each at confidence 0.7 or more, before it counts;
- a torch switched by hand (never by itself).

Defaults: wide camera at 1080p. 4K and the triple camera were no better on the bench.

- **Offline**, on photos (Mac, no simulator):
  ```bash
  cd FarmaciaKit && swift run scan-bench ~/scanner-photos        # summary
  cd FarmaciaKit && swift run scan-bench ~/scanner-photos --csv  # one row per photo
  ```
  Put the expected code last in each filename, after an underscore
  (`shiny-curved_4006381333931.jpg`, or just `_4006381333931.jpg`). Use `_none` for a
  photo with no code. Don't score iPhone names as they are: `IMG_5756.HEIC` would
  expect the code `5756`. For those, `--list` ignores the names and prints what each
  photo reads (and what was seen but not accepted) to check by eye:
  ```bash
  cd FarmaciaKit && swift run scan-bench ~/scanner-photos --list
  ```
- **On a device** (Debug build, local API): open Ajustes › Escáner (DEBUG). There you can
  switch between the old and new scanners, change the lens (wide / dual / triple for
  macro), the resolution (1080p / 4K), the number of matching reads, the wait after a
  read, and the minimum confidence. Then scan and export the CSV: one row per scanner
  opening, a read or a give-up (closed without reading, `outcome` = `none`), so read
  rates count the misses. `ms_to_read` runs from the first frame with any code in the
  box (`SightingClock`), `ms_since_open` from the opening (includes aiming);
  `top_confidence` is the best confidence seen, accepted or not.
- **Prueba automática** (same screen): pick the scans per mode and start. It runs the
  old scanner, then wide 1080p, triple 1080p and wide 4K, switching by itself at the
  target with an alert, and shows the mode and count on the scanner (`BenchPlan`).
  Debug builds keep the metrics and the plan across app launches.
- **Defaults** live in `ScanSettings` (FarmaciaKit). Legal notes are in
  `LEGAL_REVIEW.md`; licenses are in `THIRD_PARTY_NOTICES`.

## License

Private - Farmacia Operations
