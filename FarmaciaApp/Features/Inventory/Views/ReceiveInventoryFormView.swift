import SwiftUI
import FarmaciaKit

// MARK: - Receive Inventory Form View
//
// Layout (tasks/inventory-forms-redesign-epic.md), in the order the paperwork
// is read: what's arriving and how many (the hero) → who sent it, the invoice
// and the cost (the same piece of paper; supplier first, since it fills the
// cost) → sale price → lot and expiry → notes: the Recibir board's order for every
// product (Fredy, 2026-12-11; it used to move up after the quantity for products
// that expire). `ExpiryPlacement` now only orders the rows inside the lot section.
// One action at the bottom,
// always enabled; what's missing shows on the field after a tap.
// The supplier is chosen by a push, so the form presents nothing.

struct ReceiveInventoryFormView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject var authManager: AuthManager
    @ObservedObject var viewModel: InventoryViewModel

    /// The product being received (from its detail screen, or the scanner's Recibir).
    let product: Product
    /// Called after a successful receive with the saved line (quantity, stock before, cost, price, receiving id), so the
    /// parent can refresh data or keep a session tally.
    var onComplete: ((ReceivedLine) -> Void)?
    /// Set by the scanner: closing goes back to it instead of dismissing its whole sheet.
    var onClose: (() -> Void)? = nil
    /// A reminder shown under the product (the scanner's "Ya recibiste…").
    var note: String? = nil
    /// The scanner's run supplier (Recibir › "Recibiendo de"): picked over the preferred one.
    var runSupplier: RunSupplier = .unset
    /// The cost typed in Nuevo producto just before (scanner, Recibir): the server
    /// drops it without initial stock, so it would be asked for twice.
    var prefillCost: Double? = nil

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    @State private var quantity: Int?
    @State private var receivingCost = ReceivingCost()
    @State private var updateSellingPrice = false
    @State private var newSellingPrice: Double?
    @State private var marginPick = MarginPick()
    /// The Factura field is hidden: the pharmacy doesn't enter invoice numbers. Everything behind it
    /// is still wired (the field, its focus slot, the draft and the request), so bringing it back
    /// is this flag, plus showing it in the board again. `invoiceNumber` stays "" meanwhile.
    private static let showsInvoice = false
    @State private var invoiceNumber = ""
    @State private var batchNumber = ""
    /// Empty means no expiry. Saved as the 1st of the month.
    @State private var expiryMonth: MonthYear?
    /// Up top until the latest receiving says the product doesn't expire.
    @State private var expiryPlacement = ExpiryPlacement.prominent
    @State private var showLotScanner = false
    @State private var selectedSupplier: Supplier?
    @State private var notes = ""
    /// "Count it first": shown when the store's open Conteo inicial hasn't counted this product.
    @State private var countWarning: String?
    /// "Ya se recibieron…": this store received the product today or yesterday (RecentReceiving).
    @State private var recentReceiving: RepeatNote?
    /// The latest receiving's cost and supplier: the previous cost when the selected supplier has none.
    @State private var lastReceiving: ReceivingPrice.PreviousCost?
    /// One per receiving being entered: a retry (or the offline queue's replay) reuses it.
    @State private var clientRequestId = UUID().uuidString

    /// Failed taps on the button: errors show from the first one, and each one
    /// shakes the fields still missing.
    @State private var attempts = 0
    /// Saved: the button shows a checkmark for a moment before the sheet closes.
    @State private var isDone = false

    /// The form as it opened, kept in step with what it fills in itself (the
    /// preferred supplier and its last cost): the baseline for unsaved changes.
    @State private var start: ReceivingDraft?
    @State private var showDiscardConfirmation = false

    private var draft: ReceivingDraft {
        var draft = ReceivingDraft(expiryDate: expiryMonth?.firstDay() ?? .distantPast)
        draft.quantity = quantity
        draft.unitCost = receivingCost.value
        draft.updatesPrice = updateSellingPrice
        draft.newPrice = newSellingPrice
        draft.supplierId = selectedSupplier?.id
        draft.invoiceNumber = invoiceNumber
        draft.batchNumber = batchNumber
        draft.hasExpiry = expiryMonth != nil
        draft.notes = notes
        return draft
    }

    /// Anything the user entered: the sheet can't be swiped away and Cancelar
    /// asks before discarding it.
    private var hasUnsavedChanges: Bool {
        start.map { draft.hasChanges(from: $0) } ?? false
    }

    private enum Field: Hashable {
        case quantity, invoiceNumber, unitCost, sellingPrice, batchNumber, notes
    }
    @FocusState private var focusedField: Field?

    /// Top to bottom, skipping rows that aren't shown.
    private var focusOrder: FocusOrder<Field> {
        FocusOrder([.quantity] + (Self.showsInvoice ? [.invoiceNumber] : []) + [.unitCost]
            + (updateSellingPrice ? [.sellingPrice] : [])
            + [.batchNumber, .notes])
    }

    // Supplier intelligence
    @State private var productSuppliers: [ProductSupplier] = []
    /// Every store's stock, to split the delivery; empty (hidden) if the fetch fails.
    @State private var storeStock: [StoreStock] = []
    /// True from the start: the load begins as the form opens, and a tap before
    /// the task runs must wait too.
    @State private var isLoadingSuppliers = true
    /// The full supplier list (normally loaded by the product page): the preferred
    /// supplier can't be picked without it, so a tap waits for it too.
    @State private var isLoadingSupplierList = true
    /// A tap came in while the supplier's cost was loading: it continues once loaded.
    @State private var waitingForSupplier = false
    /// The product's suppliers didn't load: say so, or the empty fields look like a bug.
    @State private var suppliersFailed = false
    /// The selection and the product's supplier costs, whichever loads first.
    @State private var supplierCost = SelectedSupplierCost()
    private var supplierLastCost: Double? { supplierCost.lastCost }
    /// The cost was filled in from the supplier's last one.

    private var issues: [ReceivingForm.Issue] {
        ReceivingForm.issues(
            quantity: quantity,
            unitCost: receivingCost.value,
            updatesPrice: updateSellingPrice,
            newPrice: newSellingPrice
        )
    }

    private func field(for issue: ReceivingForm.Issue) -> Field {
        switch issue {
        case .quantity: .quantity
        case .cost: .unitCost
        case .price: .sellingPrice
        }
    }

    /// The message under `field`, once the user has tried to save.
    private func error(_ field: Field) -> String? {
        guard attempts > 0, let issue = issues.first(where: { self.field(for: $0) == field }) else { return nil }
        return issue.message
    }

    /// This store's stock: from the fresh fetch when it's in, else the cached product's.
    private var currentStock: Int? {
        StoreStock.here(storeStock, currentLocationId: authManager.currentLocation?.id) ?? product.totalInventory
    }

    /// The product's supplier cost the detail screen shows: for stock from the migration (no receivings).
    private var supplierOnRecord: ReceivingPrice.PreviousCost? {
        ReceivingPrice.supplierOnRecord(productSuppliers.map {
            UnitCost.Supplier(id: $0.id, name: $0.name, cost: $0.costDouble, isPreferred: $0.isPreferred, lastPurchase: nil)
        })
    }

    /// The selected supplier's last cost, else the latest receiving's, else the supplier on record, else the average.
    private var previousCost: ReceivingPrice.PreviousCost? {
        ReceivingPrice.previous(supplierLast: supplierLastCost, lastReceiving: lastReceiving,
                                onRecord: supplierOnRecord, average: product.averageCost)
    }

    /// Against a real last cost only (the selected supplier's, the latest receiving's, or one on record), not the average.
    private var costChange: CostChange? {
        ReceivingPrice.previous(supplierLast: supplierLastCost, lastReceiving: lastReceiving,
                                onRecord: supplierOnRecord, average: nil)
            .flatMap { CostChange(current: receivingCost.value, last: $0.cost, supplierName: $0.supplierName) }
    }

    /// The margin the product had at the old cost: the "Actual" chip.
    private var currentMargin: Double? {
        guard let price = product.sellingPrice,
              let oldCost = previousCost?.cost,
              let margin = Margin.percent(price: price, cost: oldCost),
              margin > 0
        else { return nil }
        return margin
    }

    private var marginOptions: [MarginChips.Option] {
        let cost = receivingCost.value
        var options: [MarginChips.Option] = []
        if let currentMargin {
            options.append(.init(
                label: "\(Int(currentMargin.rounded()))%",
                margin: currentMargin,
                price: ReceivingPrice.keepingMargin(
                    currentPrice: product.sellingPrice,
                    oldCost: previousCost?.cost,
                    newCost: cost
                )
            ))
        }
        options += PriceSuggestion.chips.map { margin in
            .init(label: "\(Int(margin))%", margin: margin,
                  price: cost.flatMap { PriceSuggestion.price(cost: $0, marginPercent: margin) })
        }
        return options
    }

    /// Above the button: what's missing after a failed tap (the "Entra a" row carries the total).
    private var summary: (text: String, tone: Tone)? {
        if attempts > 0, let missing = ReceivingForm.summary(issues) {
            return (missing, .critical)
        }
        return nil
    }

    /// Nothing when there's no open count or a read fails: it's a hint, never a guess.
    private func readCountWarning() async -> String? {
        guard let locationId = authManager.currentLocation?.id,
              let active: APIResponse<StockCountSession> = try? await APIClient.shared.request(
                  endpoint: .stockCountActive, queryParams: ["locationId": locationId]),
              let session = active.data,
              let entry: APIResponse<CountedEntry> = try? await APIClient.shared.request(
                  endpoint: .stockCountProductEntry(id: session.id),
                  queryParams: ["productId": product.id, "locationId": locationId])
        else { return nil }
        return ReceiveCountWarning.text(countOpen: true, counted: entry.data != nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Space.rowGap) {
                    productCard
                    productNotes
                    SectionHeader("Cantidad recibida")
                    quantityCard
                    SectionHeader("Proveedor y costo")
                    supplierCard
                    supplierFootnote
                    if product.sellingPrice != nil {
                        SectionHeader("Precio de venta")
                        priceCard
                        priceFootnote
                    }
                    SectionHeader("Lote y caducidad · opcional")
                    lotCard
                    lotFootnote
                    notesCard
                }
                .padding(.horizontal, DS.Space.gutterDetail)
                .padding(.top, 6)
            }
            .background(Color.ds.paper)
            // No edits while a save is in flight.
            .disabled(viewModel.isSubmitting || isDone || waitingForSupplier)
            .primaryActionBar(PrimaryActionBar(
                title: ReceivingForm.actionTitle(quantity: quantity),
                doneTitle: "Inventario recibido",
                summary: summary?.text,
                summaryTone: summary?.tone ?? .neutral,
                isSubmitting: viewModel.isSubmitting || waitingForSupplier,
                isDone: isDone,
                isReady: issues.isEmpty,
                ink: true,
                destination: authManager.currentLocation?.name,
                destinationDetail: ReceivingForm.entryDetail(quantity: quantity, unitCost: receivingCost.value),
                action: submit
            ))
            .sensoryFeedback(.error, trigger: attempts)
            .navigationTitle("Recibir inventario")
            .navigationBarTitleDisplayMode(.inline)
            .formKeyboard(focus: $focusedField, order: focusOrder)
            // Swiping the sheet down would lose what's been entered, or
            // interrupt a save in flight.
            .interactiveDismissDisabled(hasUnsavedChanges || viewModel.isSubmitting)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            close()
                        }
                    }
                    .disabled(viewModel.isSubmitting || isDone)
                }
            }
            .alert("No se pudo guardar", isPresented: $viewModel.showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.saveError ?? "")
            }
            .task {
                if start == nil { start = draft }
                // Fetch the product's suppliers to auto-pick the preferred one
                receivingCost.productChanged(to: product.id)
                if let cost = prefillCost {
                    // Not added to the baseline: it was typed (in Nuevo producto), so Cancelar asks first.
                    receivingCost.prefill(cost, forProductId: product.id)
                }
                await loadProductSuppliers(for: product.id)
            }
            .task { await loadSupplierList() }
            .task(id: authManager.currentLocation?.id) { countWarning = await readCountWarning() }
            // At the form's level, not on the Lote section: presented from a
            // Form cell it closed right away and took the receiving sheet with it.
            .fullScreenCover(isPresented: $showLotScanner) {
                LotScannerView { scan in
                    if let lot = scan.lot { batchNumber = lot }
                    if let expiry = scan.expiry { expiryMonth = expiry }
                }
            }
            // DEBUG lot bench: a fill this form didn't save must not mark a later save.
            // (Scan rows log as the scanner closes, after any disappear the cover causes here.)
            .onDisappear { LotLab.shared.formClosed() }
            .task(id: authManager.currentLocation?.id) { await loadHistory() }
            .task {
                guard StoreStock.isExpected(tracksInventory: product.tracksInventory,
                                            soldOnlyAtLocationId: product.soldOnlyAtLocationId) else { return }
                storeStock = await APIClient.shared.storeStock(productId: product.id)
            }
            // The full supplier list can arrive after the product's suppliers
            .onChange(of: viewModel.suppliers.map(\.id)) {
                applyPreferredSupplier()
            }
            .onChange(of: selectedSupplier) { _, supplier in
                supplierChanged(to: supplier)
            }
            .onChange(of: isLoadingSuppliers || isLoadingSupplierList) { _, loading in
                guard !loading, waitingForSupplier else { return }
                waitingForSupplier = false
                // In a Task: the preferred supplier is picked in the same update,
                // and its cost fills in its own onChange; the tap runs after both.
                Task { submit() }
            }
        }
        // On the NavigationStack, not the Cancelar button: attached to the button,
        // iOS 26 shrinks the dialog back into it before the sheet may start
        // closing — a half-second stall after Descartar (measured on device).
        // Not on the Form either: it already hosts other presentations.
        .confirmationDialog(
            "¿Descartar recepción?",
            isPresented: $showDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button("Descartar", role: .destructive) { close() }
            Button("Seguir editando", role: .cancel) {}
        } message: {
            Text("Se perderá la información que ingresaste.")
        }
    }

    // MARK: - Cards
    //
    // The board's layout, as Editar and Nuevo producto: a ScrollView of cards (hairline, no
    // shadow) under cap-label headers, not a Form. Rows inside a card are `BoardCell`s split by
    // `CardRule`s; every field keeps its `Field` id for the keyboard bar and the scroll to it.

    private var productCard: some View {
        DSCard { ProductSummaryRow(product: product, stock: currentStock) }
    }

    /// Under the product: what was just received here (the server's history covers the scanner's
    /// note), the scanner's note, an open count.
    @ViewBuilder private var productNotes: some View {
        if recentReceiving != nil || note != nil || countWarning != nil {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let recentReceiving {
                    repeatCard(recentReceiving, showsVer: true)
                } else if let note {
                    repeatCard(RepeatNote(title: note, detail: nil))
                }
                if let countWarning {
                    Label(countWarning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.s1 + 1)
        }
    }

    /// The board's warm card: a bold title, a quieter line under it.
    /// "Ver" opens this product's activity (its receivings are the evidence for "revisa que no sea la misma entrega").
    private func repeatCard(_ note: RepeatNote, showsVer: Bool = false) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s3) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Color.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                if let detail = note.detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Color.ds.ink2)
                }
            }
            if showsVer, let locationId = authManager.currentLocation?.id {
                Spacer(minLength: 0)
                NavigationLink {
                    ProductActivityLoader(product: product, locationId: locationId)
                } label: {
                    Text("Ver").font(.subheadline.weight(.semibold)).foregroundStyle(Color.blue)
                        .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.Space.s3)
        .padding(.vertical, DS.Space.s2 + 2)
        .background(Color.blue.opacity(0.14), in: .rect(cornerRadius: DS.Radius.l))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.l).strokeBorder(Color.blue.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// Small text under a card, where a Form had its footer.
    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.ds.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.s1 + 1)
    }

    private var quantityCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            QuantityStepper(
                value: $quantity,
                unit: "unidades",
                focus: $focusedField,
                field: .quantity,
                board: true
            )
            .fieldError(error(.quantity), shake: attempts, field: Field.quantity)
            // The board's quick adds: one tap adds to what's typed.
            HStack(spacing: DS.Space.s2) {
                ForEach([1, 5, 10, 20], id: \.self) { n in
                    BoardChip(title: "+\(n)", isOn: false, fills: true) {
                        focusedField = nil
                        quantity = (quantity ?? 0) + n
                    }
                    .accessibilityLabel("Agregar \(n) unidades")
                }
            }
            .buttonStyle(.plain)
            // Stock at every store: this store in ink with a bold figure, the others smaller and muted.
            let rows = StoreStock.rows(storeStock, currentLocationId: authManager.currentLocation?.id)
            if !rows.isEmpty {
                CardRule()
                VStack(spacing: DS.Space.s4) {
                    ForEach(rows) { row in
                        HStack {
                            Text(row.name)
                            Spacer()
                            Text(row.unitsText(adding: quantity))
                                .font((row.isCurrent ? Font.body.weight(.semibold) : .subheadline).monospaced())
                        }
                        .font(row.isCurrent ? .body : .subheadline)
                        .foregroundStyle(row.isCurrent ? Color.ds.ink : Color.ds.muted)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
    }

    /// What saving does to this store's stock.
    private var supplierCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink {
                SupplierPickerView(
                    suppliers: $viewModel.suppliers,
                    selectedSupplier: $selectedSupplier
                )
            } label: {
                BoardCell("Proveedor") {
                    HStack(spacing: DS.Space.s3) {
                        if isLoadingSuppliers {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel("Cargando proveedores")
                        } else {
                            Text(selectedSupplier?.name ?? "Sin proveedor")
                                .foregroundStyle(selectedSupplier == nil ? Color.ds.faint : Color.ds.ink)
                        }
                        if isPreferred {
                            Label("Preferido", systemImage: "star.fill")
                                .labelStyle(.titleAndIcon)
                                .font(.caption2.weight(.semibold))
                                .textCase(.uppercase)
                                .imageScale(.small)
                                .padding(.horizontal, DS.Spacing.xs)
                                .padding(.vertical, DS.Spacing.xxs)
                                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.s))
                                .foregroundStyle(Color.ds.ink2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ds.muted)
                    }
                    .frame(minHeight: 34)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Still focused when the picker opens, the field takes focus back on return.
            .simultaneousGesture(TapGesture().onEnded { focusedField = nil })
            .accessibilityLabel("Proveedor")
            .accessibilityValue(selectedSupplier?.name ?? "Sin proveedor")

            if Self.showsInvoice {
                CardRule()
                BoardCell("Factura · opcional", isActive: focusedField == .invoiceNumber) {
                    TextField("Factura", text: $invoiceNumber, prompt: Text("Número de factura"))
                        .font(.subheadline.monospaced())
                        .frame(minHeight: 30)
                        .formField(.invoiceNumber, focus: $focusedField)
                }
                .contentShape(.rect)
                .onTapGesture { focusedField = .invoiceNumber }
            }

            CardRule()
            BoardCell("Costo unitario · MXN", isActive: focusedField == .unitCost) {
                // Cents entry, as Nuevo producto (typing 1122 gives $11.22); its own ⊗ clears it.
                BoardMoneyField(title: "Costo unitario", value: $receivingCost.value, focus: $focusedField,
                                field: .unitCost)
                    // The board: how far it moved, beside the amount, clear of the ⊗. The arrow says it without color.
                    .overlay(alignment: .trailing) {
                        if let costChange {
                            Text(costChange.text)
                                .font(.footnote.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(costChange.tone.color)
                                .padding(.trailing, DS.minTapSize)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .fieldError(error(.unitCost), shake: attempts, field: Field.unitCost)

            // Catches supplier increases and typos; the arrow says it without color.
            if let last = ReceivingCost.lastPurchase(previousCost) {
                // The board's chip: what was paid last, with "Usar" while the cost differs from it.
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 2) {
                        CapLabel("Última compra")
                        let parts = last.split(separator: " · ", maxSplits: 1).map(String.init)
                        (Text(parts[0]).font(.footnote.monospaced().weight(.bold))
                            + Text(parts.count > 1 ? " · " + parts[1] : "").font(.footnote))
                            .foregroundStyle(Color.ds.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    if let lastCost = previousCost?.cost, receivingCost.value != lastCost {
                        Button("Usar") { useLastCost(lastCost) }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ds.ink)
                            .padding(.horizontal, 12)
                            .frame(minHeight: DS.minTapSize)
                            .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.s))
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Usar el costo de la última compra")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.ctl))
                .padding(.horizontal, DS.Space.s5)
                .padding(.bottom, DS.Space.s4)
            }
        }
        .dsCardBackground()
        .onChange(of: receivingCost.value) { _, cost in
            // A picked margin follows the cost.
            if updateSellingPrice, let price = marginPick.price(forCost: cost) {
                newSellingPrice = price
            }
        }
    }

    @ViewBuilder private var supplierFootnote: some View {
        if suppliersFailed && selectedSupplier == nil {
            footnote("No se pudieron cargar los proveedores; elige uno o escribe el costo.")
        } else if !productSuppliers.isEmpty && selectedSupplier == nil {
            footnote(productSuppliers.count == 1
                ? "1 proveedor disponible para este producto."
                : "\(productSuppliers.count) proveedores disponibles para este producto.")
        }
    }

    /// The new price's margin and profit at this cost, for the chips' header.
    private var newMarginResult: (margin: Double, profit: Double)? {
        guard let cost = receivingCost.value, let price = newSellingPrice,
              let margin = Margin.percent(price: price, cost: cost) else { return nil }
        return (margin, price - cost)
    }

    private var isPreferred: Bool {
        guard let id = selectedSupplier?.id else { return false }
        return productSuppliers.first { $0.id == id }?.isPreferred == true
    }

    @ViewBuilder
    private var priceCard: some View {
        if let currentPrice = product.sellingPrice {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                // The board's price card: the price big (the new one once chosen), its margin on the
                // right, "Otro precio ›" to change it, "Deshacer" to go back.
                let shownPrice = updateSellingPrice ? (newSellingPrice ?? currentPrice) : currentPrice
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        CapLabel(updateSellingPrice && newSellingPrice != nil ? "Precio nuevo · MXN" : "Precio · MXN")
                        Text(shownPrice.mxn)
                            .font(.title2.monospaced().weight(.semibold))
                            .foregroundStyle(Color.ds.ink)
                    }
                    Spacer()
                    if let cost = receivingCost.value, let margin = Margin.percent(price: shownPrice, cost: cost) {
                        Text("\(Int(margin.rounded()))% · \((shownPrice - cost).mxn) por unidad")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Color.ds.ink)
                    }
                }
                .accessibilityElement(children: .combine)

                // Whenever the change is on, even with no price yet (no cost to take a margin from):
                // it's the way back to the old price.
                if updateSellingPrice {
                    HStack {
                        if newSellingPrice != nil {
                            Text("Antes \(currentPrice.mxn)")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(Color.ds.muted)
                        }
                        Button { withAnimation { updateSellingPrice = false; newSellingPrice = nil } } label: {
                            Text("Deshacer")
                                .font(.footnote.weight(.semibold))
                                // The whole row, not just the word.
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.borderless)
                    }
                }

                if updateSellingPrice {
                    CapLabel("Precio para un margen de")
                    MarginChips(
                        options: marginOptions,
                        selected: marginPick.selected,
                        onSelect: { margin in
                            marginPick.selected = margin
                            newSellingPrice = marginPick.price(forCost: receivingCost.value)
                        },
                        onOther: {
                            marginPick.selected = nil
                            focusedField = .sellingPrice
                        },
                        result: newMarginResult,
                        onRelease: { marginPick.selected = nil },
                        showsHeader: false,
                        showsOther: false
                    )

                    HStack {
                        CapLabel("O escribe uno")
                        Spacer()
                        BoardMoneyField(title: "Precio", value: $newSellingPrice, focus: $focusedField,
                                        field: .sellingPrice)
                            .fixedSize()
                    }
                    .fieldError(error(.sellingPrice), shake: attempts, field: Field.sellingPrice)
                } else {
                    // The cost went up: one tap to keep the margin the product had (the onChange
                    // below does the pricing, as the "antes" chip does).
                    if costChange?.isUp == true, let currentMargin,
                       let kept = ReceivingPrice.keepingMargin(currentPrice: product.sellingPrice,
                                                               oldCost: previousCost?.cost,
                                                               newCost: receivingCost.value) {
                        Button { withAnimation { updateSellingPrice = true } } label: {
                            Text("Mantener el margen de \(Int(currentMargin.rounded()))% · \(kept.mxn)")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.s))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color.ds.ink)
                    }
                    Button { withAnimation { updateSellingPrice = true } } label: {
                        HStack(spacing: 4) {
                            Text("Otro precio")
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        // The whole row, not just the label (a borderless button only hits its content).
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(DS.Space.s5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsCardBackground()
            .onChange(of: updateSellingPrice) { _, on in
                // Keeping the margin is the usual reaction to a cost increase: one tap.
                guard on, newSellingPrice == nil, let currentMargin else { return }
                marginPick.selected = currentMargin
                newSellingPrice = marginPick.price(forCost: receivingCost.value)
            }
            .onChange(of: newSellingPrice) { _, price in
                marginPick.priceTyped(price, cost: receivingCost.value)
            }
        }
    }

    @ViewBuilder private var priceFootnote: some View {
        if updateSellingPrice {
            footnote("Con un margen elegido, el precio sigue al costo; escribe un precio para fijarlo. "
                     + PriceEditing.scopeNote(allLocations: priceAtAllLocations, syncToSquare: true,
                                              inSquare: product.hasSquareSync == true,
                                              storeName: authManager.currentLocation?.name ?? "esta sucursal",
                                              isOwner: authManager.isOwner))
        }
    }

    // MARK: - Actions

    /// "Usar" on the Última compra chip: back to the last cost, and with it no price change to make
    /// (the owner can still open "Otro precio" to raise the price at the same cost).
    private func useLastCost(_ cost: Double) {
        focusedField = nil
        receivingCost.value = cost
        withAnimation {
            updateSellingPrice = false
            newSellingPrice = nil
            marginPick.selected = nil
        }
    }

    private func submit() {
        guard !viewModel.isSubmitting, !isDone, !waitingForSupplier else { return }
        switch ReceivingSubmit.action(isLoadingProductSuppliers: isLoadingSuppliers,
                                      isLoadingSupplierList: isLoadingSupplierList,
                                      unitCost: receivingCost.value, issues: issues) {
        case .wait:
            focusedField = nil
            waitingForSupplier = true
        case .showIssues(let first):
            attempts += 1
            // Focus scrolls the field into view (.formKeyboard) and opens its keyboard.
            focusedField = field(for: first)
            if let missing = ReceivingForm.summary(issues) {
                AccessibilityNotification.Announcement(missing).post()
            }
        case .save:
            focusedField = nil
            // Set before the Task runs, so a second tap can't slip in first
            viewModel.isSubmitting = true
            Task { await saveReceiving() }
        }
    }

    /// A new price goes to every store for the owner, no question asked
    /// (tasks/price-all-locations-epic.md); Editar Precio sets one store's.
    private var priceAtAllLocations: Bool {
        PriceEditing.appliesToAllLocations(isOwner: authManager.isOwner,
                                           soldOnlyAtLocationId: product.soldOnlyAtLocationId)
    }

    private func supplierChanged(to supplier: Supplier?) {
        offerSupplierCost(supplierCost.select(supplier?.id))
    }

    /// The selected supplier's last cost into the field when it's empty. Runs after a
    /// selection and after the product's supplier costs load, since either can come
    /// first (a run supplier is picked before the costs arrive).
    private func offerSupplierCost(_ last: Double?) {
        guard let last else { return }
        // Auto-fill unit cost if empty
        if receivingCost.offerSupplierCost(last, forProductId: product.id) {
            // Filled in by the form, not the user: not an unsaved change.
            start?.unitCost = receivingCost.value
        }
    }

    // MARK: - Load Product Suppliers

    private func loadProductSuppliers(for productId: String) async {
        isLoadingSuppliers = true
        defer { isLoadingSuppliers = false }

        do {
            let response: ProductSuppliersResponse = try await APIClient.shared.request(
                endpoint: .productSuppliers(productId: productId)
            )
            productSuppliers = response.suppliers
            // A supplier already picked (the run's, or a tap while loading) gets its cost now.
            offerSupplierCost(supplierCost.costsLoaded(response.suppliers.map { ($0.id, $0.costDouble) }))
            applyPreferredSupplier()
        } catch is CancellationError {
            // The form closed: nothing to show.
        } catch {
            suppliersFailed = true
            // Supplier loading is optional, don't block the form
            print("Failed to load product suppliers: \(error)")
        }
    }

    /// Loads the full supplier list only if the product page hasn't (it usually has).
    private func loadSupplierList() async {
        defer { isLoadingSupplierList = false }
        if viewModel.suppliers.isEmpty { await viewModel.loadSuppliers() }
        // Picked here, in the same update that ends the wait, like the product's suppliers.
        // Also with the list already in: the run supplier doesn't wait for the product's.
        applyPreferredSupplier()
    }

    /// Selects the run's or the product's preferred supplier once both lists are in. Runs when
    /// either loads; onChange(of: selectedSupplier) then fills its last cost.
    private func applyPreferredSupplier() {
        let preferredId = productSuppliers.first(where: { $0.isPreferred })?.id
        guard let id = PreferredSupplier.pick(
            run: runSupplier,
            preferredId: preferredId,
            selectedId: selectedSupplier?.id,
            available: viewModel.suppliers.map(\.id)
        ) else { return }
        selectedSupplier = viewModel.suppliers.first { $0.id == id }
        // Picked by the form, not the user: not an unsaved change.
        start?.supplierId = selectedSupplier?.id
    }

    /// Side by side; stacked at accessibility text sizes.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
    }

    /// The board's order: the capture button, then Caducidad | Lote side by side.
    private var lotCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if LotScannerView.isSupported {
                Button {
                    focusedField = nil
                    showLotScanner = true
                } label: {
                    Label("Capturar caducidad y lote con la cámara", systemImage: "camera.viewfinder")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.ctl))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, DS.Space.s5)
                .padding(.vertical, 10)
                CardRule()
            }
            rowLayout {
                MonthYearPicker(title: "Caducidad", value: $expiryMonth.animation(), boardStyle: true)
                CardRule(vertical: !dynamicTypeSize.isAccessibilitySize)
                BoardCell("Lote", isActive: focusedField == .batchNumber) {
                    TextField("Lote", text: $batchNumber, prompt: Text("Número"))
                        .font(.subheadline.monospaced())
                        .frame(minHeight: 30)
                        .formField(.batchNumber, focus: $focusedField)
                }
                .contentShape(.rect)
                .onTapGesture { focusedField = .batchNumber }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .dsCardBackground()
    }

    @ViewBuilder private var lotFootnote: some View {
        if expiryPlacement == .prominent && expiryMonth == nil {
            footnote("Vacío si no tiene caducidad.")
        }
    }

    private var notesCard: some View {
        BoardCell("Notas · opcional", isActive: focusedField == .notes) {
            TextField("Notas", text: $notes, prompt: Text("Algo que deba saber el equipo"), axis: .vertical)
                .lineLimit(2...5)
                .formField(.notes, focus: $focusedField)
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .onTapGesture { focusedField = .notes }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
    }

    /// The product's receivings: the expiry placement follows the latest (up top if
    /// they can't be loaded), and this store's since yesterday give the repeat warning.
    private func loadHistory() async {
        let response: ReceivingHistoryResponse? = try? await APIClient.shared.request(
            endpoint: .listReceivingsByProduct(productId: product.id)
        )
        // A store switch restarted this load: the new one fills it in.
        guard !Task.isCancelled else { return }
        let rows = response?.data
        expiryPlacement = ExpiryPlacement(expiriesNewestFirst: rows?.map(\.expiryDate) ?? [])
        // Not filtered by store (a supplier's price isn't per store): the owner's history spans
        // every store, a manager's is their own.
        lastReceiving = ReceivingPrice.lastReceiving(
            newestFirst: rows?.map { (unitCost: $0.unitCost, supplierName: $0.supplier?.name, receivedAt: $0.receivedAt) } ?? []
        )
        guard let locationId = authManager.currentLocation?.id else { return }
        // Not loaded, but the scanner's note says what was just received: show that one.
        if rows == nil, note != nil { recentReceiving = nil; return }
        recentReceiving = RecentReceiving.note(
            rows?.map { .init(receivedAt: $0.receivedAt, quantity: $0.quantity,
                              locationId: $0.location.id, supplierName: $0.supplier?.name) },
            locationId: locationId
        )
    }

    private func saveReceiving() async {
        guard let qty = quantity,
              let cost = receivingCost.value,
              let locationId = authManager.currentLocation?.id else {
            viewModel.isSubmitting = false
            return
        }

        let before = currentStock
        let result = await viewModel.receiveInventory(ReceiveInventoryRequest(
            locationId: locationId,
            productId: product.id,
            quantity: qty,
            unitCost: cost,
            supplierId: selectedSupplier?.id,
            invoiceNumber: invoiceNumber,
            batchNumber: batchNumber,
            expiryDate: expiryMonth?.firstDay(),
            notes: notes,
            sellingPrice: updateSellingPrice ? newSellingPrice : nil,
            priceAtAllLocations: updateSellingPrice && priceAtAllLocations,
            clientRequestId: clientRequestId
        ))

        if case .saved(let receivingId, let receivedAt) = result {
            isDone = true
            // DEBUG lot bench: whether the scanned lote/caducidad were changed before saving.
            LotLab.shared.saved(lot: batchNumber.isEmpty ? nil : batchNumber, expiry: expiryMonth)
            onComplete?(ReceivedLine(quantity: qty, before: before, unitCost: cost,
                                     newPrice: updateSellingPrice ? newSellingPrice : nil,
                                     receivingId: receivingId, receivedAt: receivedAt))
            // Long enough to read the checkmark, short enough not to wait on.
            try? await Task.sleep(for: .milliseconds(600))
            close()
        }
    }
}

/// The product's activity screen, loaded on demand (the form only keeps the few receiving fields it needs).
private struct ProductActivityLoader: View {
    let product: Product
    let locationId: String
    @StateObject private var activity = ProductActivityViewModel()

    var body: some View {
        ProductActivityFullView(product: product, receivings: activity.receivings, adjustments: activity.adjustments)
            .task { await activity.loadActivity(productId: product.id, locationId: locationId) }
    }
}

/// GET /inventory/receive/product/:id, newest first (every store for the owner):
/// whether each had an expiry, and when, where and how many for the repeat warning.
private struct ReceivingHistoryResponse: Decodable {
    /// Only what's used: one row that fails to decode drops the whole history.
    struct Row: Decodable {
        struct Location: Decodable { let id: String }
        struct Supplier: Decodable { let name: String }
        let expiryDate: Date?
        let receivedAt: Date
        let quantity: Int
        /// A decimal string.
        let unitCost: String
        let location: Location
        let supplier: Supplier?
    }
    let data: [Row]
}
