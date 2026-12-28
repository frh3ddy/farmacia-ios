import SwiftUI
import FarmaciaKit

// MARK: - The store's Movimientos (board `MovTienda`), owner and manager

struct GlobalActivityHistoryView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = StoreMovementsViewModel()
    @State private var kind: StoreMovements.Kind
    @State private var period: StoreMovements.Period
    @State private var search = ""
    @State private var openRow: String?
    @FocusState private var searchFocused: Bool
    /// Another store to look at; nil is the app's.
    @State private var peekedStoreId: String?

    private var peek: StorePeek { authManager.storePeek(peekedStoreId, allowed: [.owner, .manager]) }

    init(kind: StoreMovements.Kind = .all, period: StoreMovements.Period = .week) {
        _kind = State(initialValue: kind)
        _period = State(initialValue: period)
    }

    var body: some View {
        let start = period.start()
        let found = StoreMovements.search(viewModel.rows.filter { $0.entries[0].date >= start }, search)
        let days = StoreMovements.days(found.filter { kind == .all || $0.kind == kind })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ProductsSearchBar(text: $search, prompt: "Producto, proveedor o persona", focus: $searchFocused)
                StorePeekPicker(peek: peek, selection: $peekedStoreId, action: "abrir un producto")
                    .padding(.top, DS.Space.s3)
                chips(found)
                Picker("Periodo", selection: $period) {
                    ForEach(StoreMovements.Period.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if let failure = viewModel.failure {
                    Text(failure)
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.muted)
                        .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
                        .padding(.horizontal, DS.Space.s5)
                        .dsCardBackground()
                        .padding(.top, DS.Space.s6)
                }
                if !days.isEmpty {
                    ForEach(days) { day in
                        header(day)
                        VStack(spacing: 0) {
                            ForEach(day.rows) { row in
                                if row.id != day.rows.first?.id { CardRule() }
                                movement(row)
                            }
                        }
                        .dsCardBackground()
                    }
                } else if viewModel.isLoading {
                    SkeletonCard(rows: 6, hasFigure: true)
                } else if viewModel.failure == nil {
                    empty
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
            .padding(.bottom, DS.Space.s7)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.ds.paper)
        .pullToRefresh { await load() }
        .navigationTitle("Movimientos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text("Movimientos").font(.headline)
                    Text(peek.shown?.name ?? "")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
        }
        .onChange(of: authManager.currentLocation?.id) { peekedStoreId = nil }
        .task(id: peek.shown?.id) { await load() }
        .alert("Square", isPresented: Binding(get: { viewModel.retryMessage != nil }, set: { if !$0 { viewModel.retryMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.retryMessage ?? "")
        }
    }

    private func load() async {
        guard let locationId = peek.shown?.id else { return }
        await viewModel.load(locationId: locationId)
    }

    // MARK: - Filters

    private func chips(_ rows: [StoreMovements.Row]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Space.s2) {
                ForEach(StoreMovements.Kind.allCases) { option in
                    let count = option == .all ? rows.count : rows.count { $0.kind == option }
                    BoardChip(title: "\(option.rawValue)  \(count)", isOn: kind == option) {
                        kind = kind == option ? .all : option
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .padding(.vertical, DS.Space.s2)
    }

    private var empty: some View {
        VStack(spacing: DS.Space.s2) {
            Text(search.trimmingCharacters(in: .whitespaces).isEmpty ? "Sin movimientos en este periodo" : "Nada con «\(search.trimmingCharacters(in: .whitespaces))»")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
            Text("Prueba con otro periodo o quita el filtro.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Space.s7)
        .accessibilityElement(children: .combine)
    }

    private func header(_ day: StoreMovements.Day) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            SectionHeader(day.title)
            Text(day.sum)
                .font(.caption.monospaced())
                .foregroundStyle(Color.ds.muted)
                .padding(.trailing, DS.Space.s1)
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func movement(_ row: StoreMovements.Row) -> some View {
        let isOpen = openRow == row.id
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            if row.isGroup {
                Button { withAnimation(.easeInOut(duration: 0.2)) { openRow = isOpen ? nil : row.id } } label: { MovementSummary(row: row, isOpen: isOpen) }
                    .buttonStyle(.plain)
                    .accessibilityHint(isOpen ? "Contraer" : "Mostrar los productos")
                if isOpen { lines(row) }
            } else {
                opening(row.entries[0]) { MovementSummary(row: row) }
                if row.failedCount > 0, authManager.isOwner, !peek.isReadOnly {
                    retry(row.entries[0]).padding(.leading, 28 + DS.Space.s4) // under the text, past the icon
                }
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4 + 1)
    }

    private func lines(_ row: StoreMovements.Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(row.entries) { entry in
                if entry.id != row.entries.first?.id { CardRule() }
                HStack(spacing: DS.Space.s4) {
                    opening(entry) {
                        HStack(spacing: DS.Space.s4) {
                            VStack(alignment: .leading, spacing: DS.Space.s1) {
                                Text(entry.productName)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.ds.ink)
                                Text(entry.squareFailed ? "No se envió a Square\(authManager.isOwner ? "" : " · avisa al dueño")" : entry.detail())
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(entry.squareFailed ? Tone.caution.color : Color.ds.muted)
                            }
                            Spacer(minLength: 0)
                            Text(signed(entry.quantity))
                                .font(.footnote.weight(.medium).monospaced())
                                .foregroundStyle(StockChange(quantity: entry.quantity).tone.color)
                        }
                        .frame(minHeight: DS.minTapSize)
                        .contentShape(.rect)
                        .accessibilityElement(children: .combine)
                    }
                    if entry.squareFailed, authManager.isOwner, !peek.isReadOnly { retry(entry) }
                }
                .padding(.vertical, DS.Space.s1)
            }
            if row.kind == .receivings {
                Text("Una recepción: misma persona, proveedor y sucursal, con menos de 30 min entre productos.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.vertical, DS.Space.s4)
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.chip))
    }

    private func retry(_ entry: StoreMovements.Entry) -> some View {
        Button {
            Task { await viewModel.retry(entry) }
        } label: {
            Group {
                if viewModel.retrying == entry.id { ProgressView() } else { Text("Reintentar") }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.ds.ink)
            .padding(.horizontal, DS.Space.s4)
            .frame(minHeight: 32)
            .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.chip))
            .overlay { RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(Color.ds.line, lineWidth: DS.hairline) }
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.retrying != nil)
        .accessibilityLabel("Reintentar envío a Square de \(entry.productName)")
    }

    /// Producto is the app's store: another store's movement opens nothing.
    @ViewBuilder
    private func opening(_ entry: StoreMovements.Entry, @ViewBuilder label: () -> some View) -> some View {
        if peek.isReadOnly {
            label()
        } else {
            NavigationLink { detail(entry) } label: { label() }.buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func detail(_ entry: StoreMovements.Entry) -> some View {
        if let product = viewModel.products[entry.productId] {
            ProductDetailView(product: product)
        } else {
            ContentUnavailableView("Este producto ya no está disponible", systemImage: "shippingbox")
        }
    }

    private func signed(_ quantity: Int) -> String {
        Movement(id: "", kind: .receiving, quantity: quantity, date: .now).quantityText
    }

}

/// One movement, or several grouped: also the Inventario tab's Movimientos recientes.
struct MovementSummary: View {
    let row: StoreMovements.Row
    var isOpen = false
    /// Outside a list by day: "ayer · Dolores · 10:12 a.m.".
    var showsDay = false

    var body: some View {
        let color = StockChange(quantity: row.quantity).tone.color
        return HStack(alignment: .top, spacing: DS.Space.s4) {
            Image(systemName: icon(row))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.chip))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(row.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                if let tag = row.squareTag {
                    ToneBadge(row.isGroup ? tag : "Sin enviar a Square", tone: .caution)
                }
                Text(row.subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.ds.ink2)
                Text(showsDay ? "\(DisplayDate.relative(row.entries[0].date)) · \(row.meta())" : row.meta())
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: DS.Space.s3) {
                Text(signed(row.quantity))
                    .font(.headline.weight(.medium).monospaced())
                    .foregroundStyle(color)
                if row.isGroup {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ds.muted)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func signed(_ quantity: Int) -> String {
        Movement(id: "", kind: .receiving, quantity: quantity, date: .now).quantityText
    }

    private func icon(_ row: StoreMovements.Row) -> String {
        switch row.kind {
        case .receivings: "arrow.down"
        case .transfers: "arrow.left.arrow.right"
        case .counts: "number"
        case .all, .losses, .adjustments: row.quantity < 0 ? "minus" : "plus"
        }
    }
}

// MARK: - View model

@MainActor
final class StoreMovementsViewModel: ObservableObject {
    /// The last 30 days, or the period asked for, grouped.
    @Published private(set) var rows: [StoreMovements.Row] = []
    @Published private(set) var isLoading = false
    /// What couldn't load; what did stays on screen.
    @Published private(set) var failure: String?
    @Published private(set) var retrying: String?
    @Published var retryMessage: String?
    private(set) var products: [String: Product] = [:]

    private var locationId: String?
    private var period = StoreMovements.Period.month
    private var receivings: [InventoryReceiving]?
    private var adjustments: [InventoryAdjustment]?

    func load(locationId: String, period: StoreMovements.Period = .month) async {
        self.period = period
        if self.locationId != locationId {
            self.locationId = locationId
            (receivings, adjustments, rows, failure) = (nil, nil, [], nil)
        }
        isLoading = true
        async let receivings = all { (page: ReceivingListResponse) in (page.data, page.nextCursor) } from: { .listReceivingsByLocation(locationId: locationId) }
        async let adjustments = all { (page: AdjustmentListResponse) in (page.data, page.nextCursor) } from: { .adjustmentsByLocation(locationId: locationId) }
        let (newReceivings, newAdjustments) = await (receivings, adjustments)
        // The store changed while this loaded: that load shows its own.
        guard self.locationId == locationId else { return }
        isLoading = false
        guard !Task.isCancelled else { return }
        if let newReceivings { self.receivings = newReceivings }
        if let newAdjustments { self.adjustments = newAdjustments }
        failure = MovementList(receivings: newReceivings.map { _ in [] }, adjustments: newAdjustments.map { _ in [] }).failure
        show()
    }

    func retry(_ entry: StoreMovements.Entry) async {
        guard retrying == nil, let locationId else { return }
        retrying = entry.id
        retryMessage = await SquareSyncRetry.run(entry.kind == .receiving ? .retrySquareSync(receivingId: entry.id) : .retryAdjustmentSquareSync(adjustmentId: entry.id)).message
        // The store changed meanwhile: the list is already the other one's.
        if self.locationId == locationId { await load(locationId: locationId, period: period) }
        retrying = nil
    }

    /// Every page of the period; nil if one fails.
    private func all<Page: Decodable, Item>(_ read: (Page) -> ([Item], String?), from endpoint: () -> APIEndpoint) async -> [Item]? {
        var items: [Item] = [], cursor: String?
        repeat {
            var query = ["limit": "500", "startDate": LocalDay.string(from: period.start())]
            query["cursor"] = cursor
            guard let page: Page = try? await APIClient.shared.request(endpoint: endpoint(), queryParams: query) else { return nil }
            let (data, next) = read(page)
            items += data
            cursor = next
        } while cursor != nil
        return items
    }

    private func show() {
        let receivings = receivings ?? [], adjustments = adjustments ?? []
        products = Dictionary((receivings.compactMap(\.product) + adjustments.compactMap(\.product)).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        rows = StoreMovements.rows(receivings.map {
            .init(id: $0.id, productId: $0.productId, productName: $0.product?.displayName ?? "Producto desconocido", kind: .receiving, quantity: $0.quantity,
                  date: $0.receivedAt, supplier: $0.supplier?.name, person: $0.receivedByName, note: $0.invoiceNumber.map { "Factura \($0)" },
                  unitCost: $0.unitCost, totalCost: $0.totalCost, squareFailed: SquareSync.failed(synced: $0.squareSynced, error: $0.squareSyncError))
        } + adjustments.map {
            .init(id: $0.id, productId: $0.productId, productName: $0.product?.displayName ?? "Producto desconocido", kind: .adjustment($0.type), quantity: $0.quantity,
                  date: $0.adjustedAt, person: $0.adjustedByName, note: $0.type.note(reason: $0.reason, notes: $0.notes), destination: $0.type.destination(reason: $0.reason),
                  unitCost: $0.unitCost, totalCost: $0.totalCost, squareFailed: SquareSync.failed(synced: $0.squareSynced, error: $0.squareSyncError))
        })
    }
}

#Preview {
    NavigationStack {
        GlobalActivityHistoryView()
            .environmentObject(AuthManager.shared)
    }
}
