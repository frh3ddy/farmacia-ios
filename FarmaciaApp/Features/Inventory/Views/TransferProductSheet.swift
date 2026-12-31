import SwiftUI
import FarmaciaKit

// MARK: - Transfer Product Sheet
//
// Opens on every pick or scan in Transferencias: the product, both stores' stock, this
// store's expiry dates, and how many to send (the big −/+ stepper, up to the stock). A re-pick
// opens at its listed quantity and saves over it. Swiping it down changes nothing.
// tasks/transfer-sheet-epic.md

private enum SheetField: Hashable { case quantity }

struct TransferProductSheet: View {
    let product: Product
    /// Receives the transfer; nil while none is chosen.
    let destination: Location?
    let start: Int
    /// "Agregar", or "Guardar" for a product already in the list.
    let actionTitle: String
    let onSave: (Int) -> Void

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var quantity: Int?
    /// This store's lots; nil while loading.
    @State private var lots: [TransferLots.Row]?
    @State private var lotsFailed = false
    /// Every store's stock; nil while loading, empty when it couldn't load.
    @State private var stores: [StoreStock]?
    @FocusState private var focusedField: SheetField?

    init(product: Product, destination: Location?, start: Int, actionTitle: String, onSave: @escaping (Int) -> Void) {
        self.product = product
        self.destination = destination
        self.start = start
        self.actionTitle = actionTitle
        self.onSave = onSave
        _quantity = State(initialValue: start)
    }

    /// This store's stock (its lots); `quantity` on Product is piezas por caja.
    private var available: Int { max(0, product.totalInventory ?? 0) }

    private var issue: String? { TransferDraft.lineIssue(quantity: quantity ?? 0, available: available) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: DS.Space.rowGap) {
                        DSCard {
                            VStack(alignment: .leading, spacing: DS.Space.s4) {
                                header
                                CardRule()
                                stock
                            }
                        }
                        DSCard {
                            QuantityStepper(value: $quantity, unit: "unidades", focus: $focusedField, field: .quantity,
                                            maximum: TransferDraft.stepRange(available: available).upperBound, board: true)
                                .frame(maxWidth: .infinity)
                        }
                        .id(SheetField.quantity)
                        SectionHeader("Caducidades aquí")
                        DSCard { expiries }
                    }
                    .padding(.horizontal, DS.Space.gutterDetail)
                    .padding(.vertical, DS.Space.s3)
                }
                // With large text and the keyboard up, the message above the button covered the number.
                .onChange(of: issue) {
                    guard focusedField != nil else { return }
                    Task { withAnimation { proxy.scrollTo(SheetField.quantity, anchor: .bottom) } } // once the bar has grown
                }
            }
            .background(Color.ds.paper)
            .safeAreaInset(edge: .bottom) {
                PrimaryActionBar(title: actionTitle, doneTitle: actionTitle, summary: issue, summaryTone: .critical,
                                 isSubmitting: false, isDone: false, isReady: issue == nil) {
                    guard issue == nil else { return }
                    onSave(quantity ?? 0)
                    dismiss()
                }
            }
            .navigationTitle("Transferir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
            .task { await loadLots() }
            .task {
                guard destination != nil else { return }
                let loaded = await APIClient.shared.storeStock(productId: product.id)
                if !Task.isCancelled { stores = loaded }
            }
        }
        .presentationDetents([.fraction(0.65), .large])
        .presentationDragIndicator(.visible)
    }

    // Photo beside the text, so the stepper and the stock fit without scrolling.
    private var header: some View {
        HStack(spacing: DS.Space.s5) {
            CachedProductImage(url: product.squareImageUrl, targetSize: CGSize(width: 64, height: 64)) {
                Image(systemName: "shippingbox").font(.title2).foregroundStyle(Color.ds.muted)
            }
            .frame(width: 64, height: 64)
            .background(.fill.tertiary, in: .rect(cornerRadius: DS.Radius.m))
            .clipShape(.rect(cornerRadius: DS.Radius.m))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(product.displayName).font(.headline).foregroundStyle(Color.ds.ink)
                if let sku = product.sku, !sku.isEmpty {
                    Text("SKU \(sku)").font(.caption).foregroundStyle(Color.ds.muted)
                }
            }
        }
    }

    /// Both stores side by side, above the fold: what this one has, and what the other already has.
    private var stock: some View {
        HStack(alignment: .top, spacing: DS.Space.s5) {
            stockCell("Aquí", Units.text(available))
            if let destination {
                CardRule(vertical: true)
                stockCell(PayrollEntry.shortStore(destination.name), StoreStock.receivingText(stores, locationId: destination.id))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stockCell(_ store: String, _ units: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            CapLabel(store)
            Text(units).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.ds.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var expiries: some View {
        if lotsFailed {
            StatusLabel("No se pudieron cargar las caducidades.", tone: .caution)
        } else if let lots {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                if lots.isEmpty {
                    Text("Sin existencias aquí").font(.subheadline).foregroundStyle(Color.ds.muted)
                }
                ForEach(Array(lots.enumerated()), id: \.offset) { _, row in
                    StatusLabel(row.text, tone: row.tone)
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func loadLots() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: APIResponse<[CurrentLot]> = try await APIClient.shared.request(
                endpoint: .inventoryLots,
                queryParams: ["productId": product.id, "locationId": locationId]
            )
            guard !Task.isCancelled else { return }
            lots = TransferLots.rows(response.data ?? [], onHand: available)
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            lotsFailed = true
        }
    }
}

// MARK: - Transfer Scan Sheet
//
// "Escanear productos" in Traspasar: the camera stays open for the whole run. Each code
// opens the quantity sheet over it; Agregar comes back for the next one, "Listo" ends.
// Every product is saved in the list as it's added, so closing at any point loses nothing.

struct TransferScanSheet: View {
    let draft: TransferDraft
    let destination: Location?
    let onAdd: (Product, Int) -> Void

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var product: Product?
    /// Several products have the code just read.
    @State private var choices: [Product] = []
    /// The last product added: its line is read from the list itself.
    @State private var addedId: String?
    @State private var note: (text: String, tone: Tone)?
    @State private var isLookingUp = false
    @State private var cameraFailed = false
    /// The scanner takes one read per pass; the camera (and its flashlight) stays on for the whole run.
    @State private var pass = 0
    /// Probably still in front of the camera: not read again until it leaves.
    @State private var lastCode: String?

    var body: some View {
        NavigationStack {
            // The panel is below the camera, not over it, so it never covers the code.
            VStack(spacing: 0) {
                if cameraFailed {
                    ContentUnavailableView("No se pudo usar la cámara", systemImage: "camera",
                                           description: Text("Revisa el permiso en Ajustes, o busca el producto por nombre."))
                } else {
                    ProductBarcodeScanner(simulatedData: ScanFlowSheet.simulatedCode,
                                          paused: product != nil || !choices.isEmpty || isLookingUp,
                                          pass: pass, ignoring: lastCode) { result in
                        switch result {
                        case .success(let code): Task { await lookUp(code) }
                        case .failure: cameraFailed = true
                        }
                    }
                    .clipped()
                }
                panel
            }
            .background(Color.ds.paper)
            .navigationTitle("Escanear productos")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $product, onDismiss: readyForNext) { product in
                TransferProductSheet(
                    product: product,
                    destination: destination,
                    start: draft.sheetStart(productId: product.id, available: product.totalInventory),
                    actionTitle: draft.sheetAction(productId: product.id)
                ) { quantity in
                    onAdd(product, quantity)
                    addedId = product.id
                }
            }
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            if isLookingUp {
                Label { Text("Buscando…") } icon: { ProgressView() }.foregroundStyle(Color.ds.muted)
            } else if !choices.isEmpty {
                Text("Varios productos tienen este código").font(.subheadline.weight(.semibold))
                // Up to 8: they scroll, so "Ninguno" and "Listo" stay on screen.
                if choices.count > 3 { ScrollView { choiceRows }.frame(height: 240) } else { choiceRows }
                Button("Ninguno") { choices = []; readyForNext() }.frame(minHeight: DS.minTapSize)
            } else if let note {
                StatusLabel(note.text, tone: note.tone)
            } else if let addedId, let added = draft.listedText(productId: addedId) {
                StatusLabel(added, tone: .positive)
            } else {
                Text("Apunta al código. Después de agregar un producto, escanea el siguiente.").font(.subheadline)
            }
            HStack {
                Text(draft.lines.isEmpty ? "La lista está vacía" : "En la lista: \(draft.summary)")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.ds.muted)
                Spacer(minLength: DS.Space.s4)
                Button { dismiss() } label: {
                    Text("Listo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.card)
                        .padding(.horizontal, DS.Space.s6)
                        .frame(minHeight: DS.minTapSize)
                        .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.chip))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Color.ds.ink)
        .padding(DS.Space.s5)
        .dsCardBackground()
        .padding(DS.Space.s5)
    }

    private var choiceRows: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            ForEach(choices) { choice in
                Button { choices = []; product = choice } label: {
                    ProductOptionLabel(product: choice, subtitle: TransferDraft.pickerSubtitle(sku: choice.sku, available: choice.totalInventory))
                        .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func lookUp(_ code: String) async {
        guard let store = authManager.currentLocation else { return }
        lastCode = code
        note = nil
        addedId = nil
        isLookingUp = true
        defer { isLookingUp = false }
        do {
            let matches = try await StoreCodeSearch.products(code, at: store.id)
            switch BarcodeLookup.pick(code: code, resultCount: matches.count, store: store.name) {
            case .select: product = matches[0]
            case .choose: choices = matches
            case .notFound(let text): fail(text, .caution)
            }
        } catch {
            fail("No se pudo buscar. Revisa la conexión, aparta el producto y escanéalo otra vez.", .critical)
        }
    }

    private func fail(_ text: String, _ tone: Tone) {
        note = (text, tone)
        readyForNext()
    }

    private func readyForNext() { pass += 1 }
}
