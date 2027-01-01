import SwiftUI
import FarmaciaKit

// MARK: - Inventario tab (board `Inventario`; owner and manager, `AppTabs`)

/// What enters or leaves this store's stock: the actions, what's waiting, today and the last movements.
struct InventoryHubView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var products = ProductsViewModel()
    @StateObject private var movements = StoreMovementsViewModel()
    @State private var scanEntry: ScanEntry?
    @State private var openedProduct: Product?
    /// A scanned product: pushed once the scanner has closed, or the detail loses its title.
    @State private var productAfterScan: Product?
    @State private var openedShipment: Shipment?
    @State private var pending = Pending()
    @State private var offlineQueue = OfflineQueueManager.shared

    /// What waits at `locationId`: a store switch clears it.
    private struct Pending {
        var locationId: String?
        /// By store to send to.
        var suggestions: [(store: Location, picks: TransferPicks)] = []
        var shipments: [Shipment] = []
        var count: StockCountSession?
        var hasFailed = false
        var isLoaded = false
    }

    private var locationId: String? { authManager.currentLocation?.id }

    var body: some View {
        NavigationStack {
            AlertListScreen(title: "Inventario", intro: "Todo lo que registres aquí entra o sale de esta sucursal.", reload: load) {
                tiles
                pendingSection
                todaySection
                recentSection
            }
            .storeSwitcherToolbar()
            // Each time it shows: back from any of its screens, all of this may have changed.
            .task(id: locationId) { await load() }
            // A write that waited for a connection was just sent.
            .onChange(of: offlineQueue.pendingCount) { old, new in
                if new < old { Task { await load() } }
            }
            .fullScreenCover(item: $scanEntry, onDismiss: {
                openedProduct = productAfterScan
                productAfterScan = nil
                Task { await load() }
            }) { entry in
                ScanFlowSheet(
                    lookup: { await products.lookup(code: $0, locationId: locationId) },
                    canManageInventory: authManager.canManageInventory,
                    onOpen: { productAfterScan = $0 },
                    onCreated: products.upsertProduct,
                    onStockChanged: { products.updateProduct($0) },
                    entry: entry
                )
            }
            .navigationDestination(item: $openedProduct) { ProductDetailView(product: $0) }
            .navigationDestination(item: $openedShipment) { ShipmentReceiveView(shipment: $0) { Task { await load() } } }
        }
    }

    // MARK: - Actions

    private var tiles: some View {
        VStack(spacing: DS.Space.s4) {
            Button { scanEntry = .recibir } label: { tile("Recibir", "Escanea lo que llegó", "barcode.viewfinder", isWide: true) }
            HStack(spacing: DS.Space.s4) {
                Button { scanEntry = .conteo } label: { tile("Contar", "Escanea y cuenta", "checklist") }
                NavigationLink { AdjustPickerView() } label: { tile("Ajustar o merma", "Vencido, dañado", "plus.forwardslash.minus") }
            }
            HStack(spacing: DS.Space.s4) {
                NavigationLink { TransfersView() } label: { tile("Traspasar", "A otra sucursal", "arrow.left.arrow.right") }
                NavigationLink { OpenBoxView() } label: { tile("Abrir caja", "Pasar a sueltos", "shippingbox") }
            }
        }
        .buttonStyle(.plain)
        .padding(.top, DS.Space.s4)
    }

    /// `isWide`: the full-width one, with its icon beside the text so it takes one line's height.
    private func tile(_ title: String, _ hint: String, _ icon: String, isWide: Bool = false) -> some View {
        let layout = isWide ? AnyLayout(HStackLayout(spacing: DS.Space.s4))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s3))
        return layout {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .iconBox(30)
                .background(Color.ds.paper, in: .rect(cornerRadius: DS.Radius.chip))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(hint).font(.caption).foregroundStyle(Color.ds.muted)
            }
        }
        .foregroundStyle(Color.ds.ink)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(DS.Space.s5)
        .dsCardBackground()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Pendiente

    @ViewBuilder
    private var pendingSection: some View {
        let countText = pending.isLoaded ? PendingInventory.countText(counted: pending.count?.countedProducts, isOwner: authManager.isOwner) : nil
        if pending.hasFailed || !pending.suggestions.isEmpty || !pending.shipments.isEmpty || countText != nil {
            SectionHeader("Pendiente")
            VStack(spacing: 0) {
                ForEach(pending.shipments) { shipment in
                    if shipment.id != pending.shipments.first?.id { CardRule() }
                    Button { openedShipment = shipment } label: {
                        pendingRow("Traspaso en camino · de \(PayrollEntry.shortStore(shipment.fromLocation.name))",
                                   PendingInventory.shipmentText(products: shipment.transfers.count, shippedAt: shipment.shippedAt), Color.accentColor)
                    }
                }
                ForEach(pending.suggestions, id: \.store.id) { item in
                    if !pending.shipments.isEmpty || item.store.id != pending.suggestions.first?.store.id { CardRule() }
                    NavigationLink { TransfersView() } label: {
                        pendingRow("Para traspasar · a \(PayrollEntry.shortStore(item.store.name))", item.picks.linkText(in: draft), Tone.caution.color)
                    }
                }
                if let countText {
                    if !pending.shipments.isEmpty || !pending.suggestions.isEmpty { CardRule() }
                    Group {
                        if authManager.isOwner {
                            NavigationLink { OpeningCountView(isCounting: scanEntry != nil) { scanEntry = .conteo } } label: { countRow(countText) }
                        } else {
                            Button { scanEntry = .conteo } label: { countRow(countText) }
                        }
                    }
                }
                if pending.hasFailed {
                    StatusLabel("No se pudo revisar todo lo pendiente. Desliza hacia abajo para reintentar.", tone: .caution)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(DS.Space.s5)
                }
            }
            .buttonStyle(.plain)
            .dsCardBackground()
        }
    }

    private func countRow(_ text: String) -> some View {
        pendingRow(pending.count == nil ? "Conteo general" : "Conteo general en curso", text, pending.count == nil ? Color.ds.line : Color.accentColor)
    }

    private func pendingRow(_ title: String, _ text: String, _ dot: Color) -> some View {
        HStack(spacing: DS.Space.s4) {
            Circle().fill(dot).frame(width: 8, height: 8).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(text).font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.ds.muted).accessibilityHidden(true)
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// This store's saved list: what's already in it isn't pending.
    private var draft: TransferDraft {
        TransferDraftStore.key(employeeId: authManager.currentEmployee?.id, locationId: locationId)
            .flatMap { try? TransferDraftStore.load(.standard, key: $0) } ?? TransferDraft()
    }

    // MARK: - Hoy y Movimientos recientes

    @ViewBuilder
    private var todaySection: some View {
        // Half the movements would read as the whole day.
        if movements.failure == nil, let today = InventoryToday(movements.rows) {
            SectionHeader("Hoy")
            HStack(alignment: .top, spacing: DS.Space.s5) {
                figure("Entraron", today.inText, today.inNote, Color.ds.muted)
                figure("Mermas y ajustes", today.outText, today.lossNote, Tone.critical.color)
            }
            .padding(DS.Space.s5)
            .dsCardBackground()
        }
    }

    private func figure(_ title: String, _ value: String, _ note: String?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(title).font(.caption).foregroundStyle(Color.ds.muted)
            Text(value).font(.title3.weight(.medium).monospaced()).foregroundStyle(Color.ds.ink)
            if let note { Text(note).font(.caption).monospacedDigit().foregroundStyle(color) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var recentSection: some View {
        HStack(alignment: .lastTextBaseline, spacing: DS.Space.s3) {
            SectionHeader("Movimientos recientes")
            NavigationLink { GlobalActivityHistoryView() } label: { InkLinkLabel(text: "Ver todos").font(.subheadline) }
                .buttonStyle(.plain)
        }
        let recent = movements.rows.prefix(3)
        VStack(spacing: 0) {
            ForEach(recent) { row in
                if row.id != recent.first?.id { CardRule() }
                NavigationLink { GlobalActivityHistoryView() } label: { MovementSummary(row: row, showsDay: true).padding(DS.Space.s5) }
                    .buttonStyle(.plain)
            }
            if let failure = movements.failure {
                StatusLabel(failure, tone: .critical).frame(maxWidth: .infinity, alignment: .leading).padding(DS.Space.s5)
            } else if recent.isEmpty, movements.isLoading {
                SkeletonRows(rows: 3, hasFigure: true)
            } else if recent.isEmpty {
                Text("Sin movimientos en 7 días")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .frame(maxWidth: .infinity)
                    .padding(DS.Space.s5)
            }
        }
        .dsCardBackground()
    }

    // MARK: - Load

    private func load() async {
        guard let locationId else { return }
        if pending.locationId != locationId { pending = Pending(locationId: locationId) }
        async let moved: Void = movements.load(locationId: locationId, period: .week)
        await loadPending(locationId)
        await moved
    }

    private func loadPending(_ locationId: String) async {
        let query = ["locationId": locationId]
        async let shipments: ShipmentListResponse? = try? APIClient.shared.request(endpoint: .listShipments, queryParams: query)
        async let count = activeCount(locationId)
        async let suggestions = suggestions(from: locationId)
        let (newShipments, newCount, newSuggestions) = await (shipments, count, suggestions)
        // The store changed, or the screen went: what was here stays.
        guard !Task.isCancelled, self.locationId == locationId else { return }
        if let newShipments {
            pending.shipments = newShipments.data.filter {
                ShipmentList.isToReceive(inTransit: $0.isInTransit, toLocationId: $0.toLocationId, current: locationId)
            }
        }
        if let newCount { (pending.count, pending.isLoaded) = (newCount.session, true) }
        if let newSuggestions { pending.suggestions = newSuggestions }
        pending.hasFailed = newShipments == nil || newCount == nil || newSuggestions == nil
    }

    /// Nil if it couldn't be read; a nil `session` is no count open.
    private func activeCount(_ locationId: String) async -> (session: StockCountSession?, Void)? {
        do {
            let answer: APIResponse<StockCountSession> = try await APIClient.shared.request(endpoint: .stockCountActive, queryParams: ["locationId": locationId])
            return (answer.data, ())
        } catch {
            return StockCountSession.noCountOnServer(error) ? (nil, ()) : nil
        }
    }

    private func suggestions(from locationId: String) async -> [(store: Location, picks: TransferPicks)]? {
        guard let stores: LocationListResponse = try? await APIClient.shared.request(endpoint: .listLocations) else { return nil }
        let draft = draft
        var found: [(store: Location, picks: TransferPicks)] = []
        for store in stores where store.id != locationId && store.isActive != false {
            guard let answer: TransferSuggestionsResponse = try? await APIClient.shared.request(
                endpoint: .transferSuggestions, queryParams: ["fromLocationId": locationId, "toLocationId": store.id]) else { return nil }
            let picks = TransferPicks(rows: answer.data.suggestions, skipped: answer.data.skipped)
            if !picks.left(in: draft).isEmpty { found.append((store, picks)) }
        }
        return found
    }
}

/// Ajustar o merma from the tab: the product first, by name or scanned.
private struct AdjustPickerView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var inventory = InventoryViewModel()
    @State private var picked: Product?
    @State private var adjusting: Product?
    @FocusState private var focused: Bool?

    var body: some View {
        AlertListScreen(title: "Ajustar o merma", intro: "Elige el producto; después, qué pasó y cuántas unidades.", reload: {}) {
            StackCard {
                ProductSearchPicker(selected: $picked, placeholder: "Nombre, SKU o escanea", field: true, focus: $focused, scanLabel: "Escanear producto",
                                    subtitle: { product in
                                        let units = product.totalInventory ?? 0
                                        return "Hay \(units) \(units == 1 ? "unidad" : "unidades")"
                                    })
            }
        }
        .onAppear { focused = true }
        .onChange(of: picked) { _, product in
            guard let product else { return }
            picked = nil
            focused = nil
            adjusting = product
        }
        .sheet(item: $adjusting) { product in
            AdjustmentFormView(adjustmentType: .expired, viewModel: inventory, product: product,
                               canAddStock: StockEntry.canAdd(soldOnlyAtLocationId: product.soldOnlyAtLocationId, currentLocationId: authManager.currentLocation?.id))
        }
    }
}

#Preview {
    InventoryHubView()
        .environmentObject(AuthManager.shared)
}
