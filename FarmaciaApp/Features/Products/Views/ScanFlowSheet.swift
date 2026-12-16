import SwiftUI
import FarmaciaKit

// MARK: - Scan Flow Sheet
//
// Scanning a barcode on Productos, as one sheet: scanner → (several matches)
// a list to choose from → (no match) Nuevo Producto with the code as SKU. Each
// step replaces the sheet's content with a slide-in, so there's no closing one
// sheet and opening the next (that handoff lost the prefilled SKU on the first
// try and needed a pending-code + onDismiss workaround).
// Three modes (tasks/scan-modes-epic.md): Consultar closes the sheet and opens
// the product on Productos; Recibir and Contar open its receive / count form in
// place and come back to the scanner for the next item, with the last save in a
// strip. Where each step goes is FarmaciaKit's `ScanNext`.
// Steps are swapped, not pushed: each form has its own NavigationStack, and
// closes back here through its `onClose`.

/// What a scanned code resolves to (ProductsView looks it up: loaded products,
/// the on-device cache, then the server — FarmaciaKit `BarcodeLookup`).
enum ScanOutcome {
    case open(Product)
    case choose([Product])
    case create
}

struct ScanFlowSheet: View {
    let lookup: (String) async -> ScanOutcome
    /// Recibir and Contar are offered only to employees who can manage inventory.
    let canManageInventory: Bool
    let onOpen: (Product) -> Void
    /// A product created from an unknown code (Nuevo Producto).
    let onCreated: (Product) -> Void
    /// A receive or count saved: Productos refreshes the product's row.
    let onStockChanged: (Product) -> Void
    /// Where the scanner opened: it fixes the mode (no switch on screen).
    var entry: ScanEntry = .productos

    @Environment(\.dismiss) private var dismiss
    /// One for the whole run: the supplier list loads once, not per item.
    @StateObject private var inventoryViewModel = InventoryViewModel()
    @State private var step: Step = .scan
    @State private var isLookingUp = false
    /// No camera or no permission: say so in the sheet instead of closing it silently.
    @State private var cameraFailed = false
    /// The last receive or count, and its product (the strip opens it).
    @State private var recent: (save: RecentScanSave, product: Product)?
    /// Recibir's "Recibiendo de": the delivery's supplier, picked over each product's
    /// preferred one until the sheet closes (tasks/receiving-run-supplier-epic.md).
    @State private var runSupplier: Supplier?
    /// A choice was made: "Sin proveedor" is then none for every form, not "use the preferred".
    @State private var runSupplierChosen = false
    @State private var showsRunSupplierPicker = false
    /// The store's open Conteo inicial, so counters see that Contar is going to it.
    @State private var openCount: StockCountSession?
    /// What this run has saved (mode, supplier and store held), for the session bar, the summary and Deshacer.
    @State private var session: ScanSession?
    /// The products of this run's saved lines, by id: the summary's per-line Deshacer refreshes their stock.
    @State private var savedProducts: [String: Product] = [:]
    @State private var toast: ScanToast?
    @State private var showsSummary = false
    /// The search under the camera: a name, an active ingredient or a code, for what has no barcode or won't scan.
    @State private var query = ""
    @State private var results: [Product] = []
    @FocusState private var searchFocused: Bool
    @State private var scannerGeneration = 0
    @EnvironmentObject private var authManager: AuthManager

    private var mode: FarmaciaKit.ScanMode {
        entry.mode(canManageInventory: canManageInventory)
    }

    private enum Step: Equatable {
        case scan
        case choose(code: String, candidates: [Product])
        case create(code: String)
        /// The note is worked out on the way in, so it doesn't change as the save lands.
        /// `cost`: typed in Nuevo producto just before.
        case receive(Product, note: String?, cost: Double?)
        case count(Product, note: String?)
    }

    var body: some View {
        Group {
            switch step {
            case .scan:
                scanner
            case .choose(let code, let candidates):
                BarcodeCandidatesList(
                    code: code,
                    candidates: candidates,
                    onSelect: { route(.matched, product: $0) },
                    onCreate: { show(.create(code: code)) },
                    onCancel: { route(.closed) }
                )
                .transition(.push(from: .trailing))
            case .create(let code):
                // The code is the new product's barcode (the server makes the SKU); a
                // 14-digit read of an EAN-13 is saved as the 13 digits on the box.
                CreateProductView(
                    prefillBarcode: BarcodeLookup.newProductBarcode(code),
                    showsInitialStock: mode.createShowsInitialStock,
                    onCreated: onCreated,
                    onClose: { product, cost in
                        if let product { route(.created(cost: cost), product: product) } else { route(.closed) }
                    }
                )
                .transition(.push(from: .trailing))
            case .receive(let product, let note, let cost):
                ReceiveInventoryFormView(
                    viewModel: inventoryViewModel,
                    product: product,
                    onComplete: { line in
                        saved(product, .received(line.quantity),
                              item: ScanSession.Item(productId: product.id, name: product.displayName, received: line))
                    },
                    onClose: { route(.closed) },
                    note: note,
                    runSupplier: RunSupplier(chosen: runSupplierChosen, id: runSupplier?.id),
                    prefillCost: cost
                )
                .transition(.push(from: .trailing))
            case .count(let product, let note):
                AdjustmentFormView(
                    adjustmentType: .countCorrection,
                    viewModel: inventoryViewModel,
                    product: product,
                    onCounted: { before, counted in
                        saved(product, .counted(before: before, counted: counted),
                              item: ScanSession.Item(productId: product.id, name: product.displayName, quantity: counted,
                                                     before: before, unitCost: product.averageCost, newPrice: nil, receivingId: nil))
                    },
                    onClose: { route(.closed) },
                    note: note
                )
                .transition(.push(from: .trailing))
            }
        }
        // Not on the scanner itself: it's swapped out while a form is showing.
        .alert("Square", isPresented: $inventoryViewModel.showsSquareWarning) {
            Button("OK") {}
        } message: {
            Text(inventoryViewModel.squareWarning ?? "")
        }
        // Here, not on the strip: the strip appears with the save already in it.
        // Counts only: the receive form's button already plays it on save.
        .sensoryFeedback(.success, trigger: recent?.save) { _, save in
            if case .counted = save?.kind { true } else { false }
        }
    }

    private var scanner: some View {
        NavigationStack {
            Group {
                if ScanSetup.needsSupplier(mode: mode, supplierChosen: runSupplierChosen) {
                    supplierGate
                } else if cameraFailed {
                    ContentUnavailableView("No se pudo usar la cámara", systemImage: "camera",
                                           description: Text("Revisa el permiso de cámara en Ajustes."))
                } else {
                    // Reads are ignored while the search is in use (a barcode drifting into view mid-typing must not open a
                    // product). The scanner takes one read per opening, so it is rebuilt when the search ends.
                    ProductBarcodeScanner(simulatedData: Self.simulatedCode, paused: searchInUse, completion: handleScan)
                        .id(scannerGeneration)
                }
            }
            .ignoresSafeArea(edges: .bottom)
            // Tapping the camera area ends an empty search (the scanner is paused while it is in use).
            .overlay {
                if searchFocused {
                    Color.clear.contentShape(.rect).onTapGesture { searchFocused = false }
                }
            }
            // The camera's dark base: the header's white text must read before it starts, and on the supplier gate.
            .background(Color(white: 0.1).ignoresSafeArea())
            .overlay {
                if isLookingUp {
                    ProgressView("Buscando…")
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.l))
                }
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: DS.Spacing.s) {
                    if searchFocused || !query.isEmpty { searchResults }
                    if let toast, !searchFocused {
                        ScanToastView(toast: toast) { await undo(toast) }
                    }
                    if let session, !session.isEmpty, !searchFocused {
                        ScanSessionBar(session: session, canSeeCosts: canManageInventory) { showsSummary = true }
                    }
                    if let recent, !searchFocused {
                        RecentSaveStrip(text: recent.save.text) { open(recent.product) }
                    }
                    if !ScanSetup.needsSupplier(mode: mode, supplierChosen: runSupplierChosen) { searchField }
                }
                .animation(.smooth, value: toast?.id)
            }
            // Restarts when the search loses focus, so a toast hidden while typing (Deshacer) isn't lost unseen.
            .task(id: ToastTimer(id: toast?.id, hidden: searchFocused)) {
                guard toast != nil, !searchFocused else { return }
                try? await Task.sleep(for: .seconds(4))
                // A newer toast cancels this timer; `try?` hides that, and clearing then would wipe the new one.
                guard !Task.isCancelled else { return }
                toast = nil
            }
            .sheet(isPresented: $showsSummary) {
                if let session {
                    ScanSessionSummary(session: session, canSeeCosts: canManageInventory,
                                       mode: mode == .receive ? .receive : .count,
                                       undoLine: { await undoLine($0) }) { dismiss() }
                }
            }
            .safeAreaInset(edge: .top) { glassHeader }
            .task(id: mode) {
                guard mode == .count, let locationId = authManager.currentLocation?.id else { return }
                let active: APIResponse<StockCountSession>? = try? await APIClient.shared.request(
                    endpoint: .stockCountActive,
                    queryParams: ["locationId": locationId]
                )
                openCount = active?.data
            }
            .navigationDestination(isPresented: $showsRunSupplierPicker) {
                SupplierPickerView(suppliers: $inventoryViewModel.suppliers, selectedSupplier: runSupplierSelection)
            }
            .toolbar(showsRunSupplierPicker ? .visible : .hidden, for: .navigationBar)
        }
    }
    /// The board's glass header: X (or Terminar once something is saved), the mode as the title, and the
    /// pills for the store and the delivery's supplier.
    private var glassHeader: some View {
        VStack(spacing: DS.Spacing.s) {
            ZStack {
                Text(mode.title).font(.headline)
                HStack {
                    Button {
                        if let session, !session.isEmpty { showsSummary = true } else { dismiss() }
                    } label: {
                        if let session, !session.isEmpty {
                            Text(session.closeLabel).font(.subheadline.weight(.semibold)).padding(.horizontal, DS.Spacing.m)
                        } else {
                            Image(systemName: "xmark").font(.body.weight(.semibold))
                        }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .background(.ultraThinMaterial, in: .capsule)
                    .accessibilityLabel(session?.closeLabel ?? "Cerrar")
                    Spacer()
                }
            }
            // The full pills if they fit, else the store without its verb.
            ViewThatFits(in: .horizontal) {
                pillsRow(compact: false)
                pillsRow(compact: true)
                pillsRow(compact: true, stacked: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal)
        .padding(.top, DS.Spacing.xs)
        .padding(.bottom, DS.Spacing.s)
    }
    /// `stacked`: at the largest text sizes a long store plus a long supplier don't fit side by side, so the
    /// pills go one under the other instead of clipping.
    private func pillsRow(compact: Bool, stacked: Bool = false) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.s))
                             : AnyLayout(HStackLayout(spacing: DS.Spacing.s))
        return layout {
            headerPill {
                Label {
                    if compact {
                        Text(storeName).bold()
                    } else {
                        Text(mode == .receive ? "Recibiendo en " : mode == .count ? "Contando en " : "En ") + Text(storeName).bold()
                    }
                } icon: { Image(systemName: "mappin") }
            }
            if mode == .receive {
                Button { showsRunSupplierPicker = true } label: {
                    headerPill(warn: !runSupplierChosen) {
                        HStack(spacing: DS.Spacing.xs) {
                            if runSupplierChosen {
                                Text("de ") + Text(runSupplierName).bold()
                            } else {
                                Text("Elige proveedor").bold()
                            }
                            Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recibiendo de")
                .accessibilityValue(runSupplierName)
            }
            if mode == .count, openCount != nil {
                headerPill { Label("Conteo inicial en curso", systemImage: "checklist") }
            }
        }
        .lineLimit(1)
    }
    private func headerPill<Content: View>(warn: Bool = false, @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(.subheadline)
            .padding(.horizontal, DS.Spacing.m)
            .frame(minHeight: 36)
            .background(warn ? AnyShapeStyle(Color.orange.opacity(0.55)) : AnyShapeStyle(.ultraThinMaterial), in: .capsule)
    }
    /// Recibir asks who the delivery is from before the camera opens ("Sin proveedor" is an answer too).
    /// Typing, or results on screen.
    private var searchInUse: Bool { searchFocused || !query.isEmpty }

    private var searchField: some View {
        HStack(spacing: DS.Spacing.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Nombre, sustancia o código", text: $query)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit { searchFocused = false }
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Borrar búsqueda")
            }
        }
        .padding(DS.Spacing.m)
        .background(.regularMaterial, in: .capsule)
        .padding(.horizontal)
        .padding(.bottom, DS.Spacing.s)
        .task(id: query) { await search() }
        .onChange(of: searchInUse) { _, inUse in
            if !inUse { scannerGeneration += 1 }
        }
    }

    @ViewBuilder private var searchResults: some View {
        if results.isEmpty {
            Text(query.isEmpty ? "Prueba con la sustancia activa o escanea el código." : "Sin resultados")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(DS.Spacing.l)
                .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.l))
                .padding(.horizontal)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(results) { product in
                        Button {
                            searchFocused = false
                            query = ""
                            route(.matched, product: product)
                        } label: {
                            ProductOptionLabel(product: product, subtitle: product.sku ?? "")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(DS.Spacing.m)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }
            .frame(maxHeight: 360)
            .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.l))
            .padding(.horizontal)
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let locationId = authManager.currentLocation?.id else {
            results = []
            return
        }
        try? await Task.sleep(for: .milliseconds(300)) // a newer keystroke cancels this one
        guard !Task.isCancelled else { return }
        let response: ProductListResponse? = try? await APIClient.shared.request(
            endpoint: .listProducts,
            queryParams: ["search": text, "limit": "20", "locationId": locationId]
        )
        guard !Task.isCancelled else { return }
        results = response?.data ?? []
    }

    private var supplierGate: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("¿De quién recibes?").font(.title3.weight(.semibold))
            Text("Se usa para toda la recepción: no tendrás que elegirlo en cada producto. Puedes cambiarlo arriba.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: DS.Spacing.s) {
                    ForEach(inventoryViewModel.suppliers) { supplier in
                        gateRow(supplier.name, detail: "Proveedor") {
                            runSupplier = supplier
                            runSupplierChosen = true
                        }
                    }
                    gateRow("Sin proveedor", detail: "Cada producto usa el suyo, si tiene") {
                        runSupplier = nil
                        runSupplierChosen = true
                    }
                }
            }
            .frame(maxHeight: 340)
            if inventoryViewModel.suppliersFailed && inventoryViewModel.suppliers.isEmpty {
                Text("No se pudieron cargar los proveedores.")
                    .font(.caption)
                    .foregroundStyle(Tone.critical.color)
            }
        }
        .padding(DS.Spacing.l)
        .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.l))
        .padding(.horizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, DS.Spacing.l)
        .task {
            if inventoryViewModel.suppliers.isEmpty { await inventoryViewModel.loadSuppliers() }
        }
    }
    private func gateRow(_ title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .foregroundStyle(Color.ds.ink)
            .padding(DS.Spacing.m)
            .background(Color.ds.ink.opacity(0.06), in: .rect(cornerRadius: DS.Radius.m))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Pushes the supplier list; the camera comes back when it pops.
    private var runSupplierRow: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Button {
                showsRunSupplierPicker = true
            } label: {
                LabeledContent("Recibiendo de") {
                    HStack(spacing: DS.Spacing.xs) {
                        Text(runSupplierName)
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .font(.subheadline)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // One label and value; the LabeledContent inside a Button read "Recibiendo de" twice.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Recibiendo de")
            .accessibilityValue(runSupplierName)
            .accessibilityAddTraits(.isButton)
            if inventoryViewModel.suppliersFailed && inventoryViewModel.suppliers.isEmpty {
                Text("No se pudieron cargar los proveedores.")
                    .font(.caption)
                    .foregroundStyle(Tone.critical.color)
            }
        }
        .task {
            if inventoryViewModel.suppliers.isEmpty { await inventoryViewModel.loadSuppliers() }
        }
    }

    private var runSupplierName: String {
        runSupplierChosen ? runSupplier?.name ?? "Sin proveedor" : "Elegir proveedor"
    }

    /// The picker writes nil for "Sin proveedor" too; picking anything counts as a choice.
    private var runSupplierSelection: Binding<Supplier?> {
        Binding(
            get: { runSupplier },
            set: { runSupplier = $0; runSupplierChosen = true }
        )
    }

    private func handleScan(result: Result<String, Error>) {
        switch result {
        case .success(let code):
            guard ScanSetup.cameraRuns(mode: mode, supplierChosen: runSupplierChosen, isSearching: searchInUse) else { return }
            Task {
                isLookingUp = true
                let outcome = await lookup(code)
                isLookingUp = false
                switch outcome {
                case .open(let product):
                    route(.matched, product: product)
                case .choose(let candidates):
                    route(.severalMatched, code: code, candidates: candidates)
                case .create:
                    route(.unknown, code: code)
                }
            }
        case .failure:
            cameraFailed = true
        }
    }

    private func route(_ event: ScanEvent, product: Product? = nil, code: String = "", candidates: [Product] = []) {
        switch ScanNext.after(event, in: mode) {
        case .openDetail: if let product { open(product) }
        case .receive(let cost): if let product { show(.receive(product, note: repeatNote(product, .receive), cost: cost)) }
        case .count: if let product { show(.count(product, note: repeatNote(product, .count))) }
        case .choose: show(.choose(code: code, candidates: candidates))
        case .create: show(.create(code: code))
        case .scan: show(.scan)
        case .close: dismiss()
        }
    }

    private func repeatNote(_ product: Product, _ mode: FarmaciaKit.ScanMode) -> String? {
        recent?.save.repeatNote(productId: product.id, mode: mode)
    }

    private func saved(_ product: Product, _ kind: RecentScanSave.Kind, item: ScanSession.Item) {
        recent = (RecentScanSave(productId: product.id, name: product.displayName, kind: kind), product)
        savedProducts[product.id] = product
        onStockChanged(product)
        let sessionKind: ScanSession.Kind = mode == .receive
            ? .receive(supplier: runSupplierChosen ? runSupplier?.name : nil) : .count
        var next = ScanSession.continuing(session, kind: sessionKind, store: storeName)
        next.add(item)
        session = next
        let sessionMode: FarmaciaKit.ScanMode = mode == .receive ? .receive : .count
        // A count that matched has nothing to announce.
        guard let title = item.toastTitle(mode: sessionMode) else { return }
        toast = ScanToast(title: title, detail: item.toastDetail(mode: sessionMode, store: storeName),
                          item: item.canUndo() ? item : nil, product: product)
    }

    private var storeName: String { authManager.currentLocation?.name ?? "" }

    /// Deshacer: the server reverses the receiving only inside the hour and while nothing touched the lot.
    private func undo(_ shown: ScanToast) async {
        guard let item = shown.item, let receivingId = item.receivingId else { return }
        let outcome = await inventoryViewModel.reverseReceiving(id: receivingId)
        if case .undone = outcome {
            session?.remove(receivingId: receivingId)
            if recent?.product.id == shown.product.id { recent = nil }
            onStockChanged(shown.product)
        }
        let text = outcome.message.isEmpty ? "Recepción deshecha" : outcome.message
        toast = ScanToast(title: text, detail: nil, item: outcome.endsOffer ? nil : item, product: shown.product)
    }

    /// Deshacer from the summary: nil when it worked (the line is gone), else what to tell the user.
    private func undoLine(_ item: ScanSession.Item) async -> String? {
        guard let receivingId = item.receivingId, let product = savedProducts[item.productId] else {
            return "No se pudo deshacer"
        }
        let outcome = await inventoryViewModel.reverseReceiving(id: receivingId)
        guard case .undone = outcome else { return outcome.message.isEmpty ? "No se pudo deshacer" : outcome.message }
        session?.remove(receivingId: receivingId)
        if recent?.product.id == product.id { recent = nil }
        onStockChanged(product)
        if session?.isEmpty ?? true { showsSummary = false }
        return nil
    }
    private func show(_ next: Step) {
        withAnimation(.smooth) { step = next }
    }

    /// Opening happens on Productos (its navigation), so the sheet closes.
    private func open(_ product: Product) {
        onOpen(product)
        dismiss()
    }

    /// The simulator has no camera: tapping the scanner sends this code.
    /// Set it with `xcrun simctl spawn booted defaults write <bundle id> simScanCode <code>`.
    /// Sueltos' scanner uses it too.
    static var simulatedCode: String {
        #if DEBUG
        UserDefaults.standard.string(forKey: "simScanCode") ?? ""
        #else
        ""
        #endif
    }
}

private extension FarmaciaKit.ScanMode {
    var title: String {
        switch self {
        case .consult: "Consultar"
        case .receive: "Recibir"
        case .count: "Contar"
        }
    }
}

// MARK: - Recently Saved

/// The last receive or count, under the viewfinder; tapping it opens the product
/// to check or correct it.
private struct RecentSaveStrip: View {
    let text: String
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            Label {
                Text(text)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Tone.positive.color)
            }
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .lineLimit(2)
                .truncationMode(.middle)
                .padding(.horizontal, DS.Spacing.l)
                .padding(.vertical, DS.Spacing.m)
                .background(.regularMaterial, in: .capsule)
        }
        .buttonStyle(.plain)
        .padding(.bottom, DS.Spacing.xl)
        .padding(.horizontal)
        .accessibilityHint("Abre el producto")
        .accessibilityInputLabels(["Último guardado", "Abrir producto"])
    }
}

// MARK: - Session

/// The line under the viewfinder after a save; "Deshacer" while the receiving can still be reversed.
private struct ToastTimer: Equatable { let id: UUID?; let hidden: Bool }

private struct ScanToast: Equatable {
    let id = UUID()
    let title: String
    let detail: String?
    /// The receiving "Deshacer" would reverse; nil when there is nothing to undo.
    let item: ScanSession.Item?
    let product: Product
    static func == (lhs: ScanToast, rhs: ScanToast) -> Bool { lhs.id == rhs.id }
}

private struct ScanToastView: View {
    let toast: ScanToast
    let undo: () async -> Void
    @State private var isUndoing = false
    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(toast.title).font(.subheadline.weight(.semibold))
                if let detail = toast.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            Spacer(minLength: 0)
            if toast.item != nil {
                Button("Deshacer") {
                    isUndoing = true
                    Task { await undo(); isUndoing = false }
                }
                .font(.subheadline.weight(.semibold))
                .disabled(isUndoing)
            }
        }
        .padding(.horizontal, DS.Spacing.l)
        .padding(.vertical, DS.Spacing.m)
        .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.l))
        .padding(.horizontal)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }
}

/// The run's tally: title, how many, and the figure; tapping it opens the summary.
private struct ScanSessionBar: View {
    let session: ScanSession
    let canSeeCosts: Bool
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(session.subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: DS.Spacing.m)
                Text(session.figure(canSeeCosts: canSeeCosts)).font(.headline.monospacedDigit())
                Image(systemName: "chevron.up").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, DS.Spacing.l)
            .padding(.vertical, DS.Spacing.m)
            .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.l))
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .accessibilityHint("Abre el resumen")
    }
}

/// The run's summary, as the board: header, one card of lines (each with Deshacer inside its hour), a totals
/// card, and the two buttons. Every line is already saved; "Terminar" only closes the sitting.
private struct ScanSessionSummary: View {
    let session: ScanSession
    let canSeeCosts: Bool
    let mode: FarmaciaKit.ScanMode
    /// Reverses one line; nil when it worked, else the message to show under it.
    let undoLine: (ScanSession.Item) async -> String?
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var undoing: UUID?
    @State private var failures: [UUID: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.summaryTitle).font(.title3.weight(.bold))
                Text(session.summarySubtitle).font(.subheadline).foregroundStyle(Color.ds.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.s5)
            .padding(.top, DS.Space.s5)
            ScrollView {
                VStack(spacing: DS.Space.s3) {
                    DSCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(session.items.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { Divider() }
                                line(item)
                            }
                        }
                    }
                    DSCard(padding: 0) {
                        VStack(spacing: 0) {
                            let totals = session.totals(canSeeCosts: canSeeCosts)
                            ForEach(Array(totals.enumerated()), id: \.offset) { index, row in
                                if index > 0 { Divider() }
                                HStack {
                                    Text(row.label)
                                    Spacer()
                                    Text(row.value).font(.body.monospacedDigit().weight(.semibold))
                                }
                                .padding(.horizontal, DS.Space.s5).padding(.vertical, DS.Space.s4)
                            }
                        }
                    }
                    Text("Cada producto ya quedó guardado al agregarlo. Terminar solo cierra la sesión.")
                        .font(.footnote).foregroundStyle(Color.ds.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DS.Space.s2)
                }
                .padding(DS.Space.s5)
            }
            HStack(spacing: DS.Space.s3) {
                Button { dismiss() } label: {
                    Text("Seguir escaneando").font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s3)
                        .foregroundStyle(Color.ds.ink)
                        .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.l))
                        .overlay(RoundedRectangle(cornerRadius: DS.Radius.l).strokeBorder(Color.ds.muted.opacity(0.3), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                Button { dismiss(); onDone() } label: {
                    Text(session.finishLabel).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).padding(.vertical, DS.Space.s3)
                        .foregroundStyle(Color.ds.card)
                        .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.l))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, DS.Space.s5).padding(.vertical, DS.Space.s3)
        }
        .background(Color.ds.paper)
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private func line(_ item: ScanSession.Item) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.body.weight(.medium))
                    Text(item.detail(canSeeCosts: canSeeCosts, mode: mode))
                        .font(.caption).foregroundStyle(Color.ds.muted).monospacedDigit()
                }
                Spacer(minLength: DS.Space.s3)
                Text(mode == .count ? item.differenceText : "+\(item.quantity)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(mode == .count && (item.difference ?? 0) < 0 ? Tone.critical.color : Tone.positive.color)
            }
            if mode == .receive, item.canUndo() {
                Button {
                    Task {
                        undoing = item.id
                        failures[item.id] = await undoLine(item)
                        undoing = nil
                    }
                } label: {
                    Text(undoing == item.id ? "Deshaciendo…" : "Deshacer").font(.subheadline.weight(.semibold))
                }
                .disabled(undoing != nil)
            }
            if let failure = failures[item.id] {
                Text(failure).font(.footnote).foregroundStyle(Tone.critical.color)
            }
        }
        .padding(.horizontal, DS.Space.s5).padding(.vertical, DS.Space.s4)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Candidates

/// Several products match the scanned code: pick one, or create a new one.
private struct BarcodeCandidatesList: View {
    let code: String
    let candidates: [Product]
    let onSelect: (Product) -> Void
    let onCreate: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(candidates) { product in
                        Button {
                            onSelect(product)
                        } label: {
                            HStack(spacing: DS.Spacing.m) {
                                Image(systemName: "shippingbox.fill")
                                    .foregroundStyle(.tint)
                                    .frame(width: 32)

                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(product.displayName)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    if let sku = product.sku {
                                        Text("SKU: \(sku)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: DS.Spacing.xs) {
                                    if let price = product.formattedPrice {
                                        Text(price)
                                            .font(.subheadline)
                                            .bold()
                                    }
                                    if let stock = product.totalInventory {
                                        Text("\(stock) uds")
                                            .font(.caption)
                                            .foregroundStyle(stock > 0 ? Color.secondary : Tone.critical.color)
                                    }
                                }
                            }
                            .padding(.vertical, DS.Spacing.xs)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Resultados para \"\(code)\"")
                }

                Section {
                    Button {
                        onCreate()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text("Crear producto nuevo")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("SKU: \(code)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(Tone.positive.color)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Seleccionar Producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", action: onCancel)
                }
            }
        }
    }
}
