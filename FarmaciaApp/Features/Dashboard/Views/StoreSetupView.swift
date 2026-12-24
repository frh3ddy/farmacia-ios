import SwiftUI
import FarmaciaKit

/// "Configurar {sucursal}" (board Configurar): the owner's list of what the store still needs.
struct StoreSetupView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var products = ProductsViewModel()
    @State private var setup: StoreSetup?
    /// Every store's part of who receives; empty until it loads.
    @State private var receiving: [StoreReceiving] = []
    @State private var hasFailed = false
    @State private var showsReceiving = false
    @State private var scanEntry: ScanEntry?
    @State private var openedProduct: Product?

    private var locationId: String? { authManager.currentLocation?.id }
    private var storeName: String { authManager.currentLocation?.name ?? "la sucursal" }
    private var names: [String: String] {
        Dictionary(authManager.availableLocations.map { ($0.id, $0.name) }) { first, _ in first }
    }
    private var plan: ReceivingPlan? { receiving.isEmpty ? nil : ReceivingPlan(receiving) }

    var body: some View {
        AlertListScreen(title: "Configurar \(PayrollEntry.shortStore(storeName))", intro: setup?.lead(storeName: storeName) ?? "", reload: load) {
            if let setup {
                SetupBar(setup: setup)
                    .padding(.top, DS.Space.s4)
                if hasFailed {
                    StatusLabel("No se pudo actualizar. Desliza hacia abajo para reintentar.", tone: .caution)
                        .font(.caption)
                        .padding(.top, DS.Space.s4)
                }
                SectionHeader(setup.listTitle)
                    .padding(.top, DS.Space.s6)
                    .padding(.bottom, DS.Space.s3)
                VStack(spacing: 0) {
                    let rows = setup.rows(storeName: storeName, plan: plan?.title(names: names), storeCount: names.count)
                    ForEach(rows, id: \.kind) { row in
                        if row != rows.first { CardRule() }
                        SetupRow(row: row) { button(row) }
                    }
                }
                .dsCardBackground()
                Text("Las reglas de alertas y la nómina no están aquí: ya traen valores que funcionan.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s5)
            } else if hasFailed {
                AlertFailure()
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Space.s7)
            }
        }
        // Each time it shows: back from any of its screens, an item may be done.
        .task(id: locationId) { await load() }
        .sheet(isPresented: $showsReceiving) {
            ReceivingPlanView(stores: receiving, names: names) { Task { await load() } }
        }
        .fullScreenCover(item: $scanEntry, onDismiss: { Task { await load() } }) { entry in
            ScanFlowSheet(
                lookup: { await products.lookup(code: $0, locationId: locationId) },
                canManageInventory: authManager.canManageInventory,
                onOpen: { openedProduct = $0 },
                onCreated: products.upsertProduct,
                onStockChanged: { products.updateProduct($0) },
                entry: entry
            )
        }
        .navigationDestination(item: $openedProduct) { ProductDetailView(product: $0) }
    }

    @ViewBuilder private func button(_ row: StoreSetup.Row) -> some View {
        if let action = row.action {
            let label = SetupButtonLabel(title: action, isDone: row.isDone)
            Group {
                switch row.kind {
                case .pins: NavigationLink { EmployeesView() } label: { label }
                case .recurring: NavigationLink { RecurrentesView() } label: { label }
                case .count: NavigationLink { OpeningCountView(isCounting: scanEntry != nil) { scanEntry = .conteo } } label: { label }
                case .receiving:
                    // Without every store's part, a change could leave them half set.
                    Button { showsReceiving = true } label: { label }.disabled(receiving.isEmpty)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(action): \(row.title)")
        }
    }

    private func load() async {
        guard let locationId else { return }
        do {
            async let setup: ReportResponse<StoreSetup> = APIClient.shared.request(endpoint: .storeSetup, queryParams: ["locationId": locationId])
            async let receiving = StoreReceiving.all(authManager.availableLocations.map(\.id))
            let answer = try await (setup, receiving)
            guard locationId == self.locationId else { return }
            self.setup = answer.0.data
            self.receiving = answer.1
            hasFailed = false
        } catch {
            if locationId == self.locationId, !NetworkError.isCancellation(error) { hasFailed = true }
        }
    }
}

extension StoreReceiving {
    /// Every store's part, one request each.
    static func all(_ storeIds: [String]) async throws -> [StoreReceiving] {
        try await withThrowingTaskGroup(of: StoreReceiving.self) { group in
            for id in storeIds {
                group.addTask {
                    let answer: ReportResponse<StoreReceiving> = try await APIClient.shared.request(endpoint: .stockAlertSettings, queryParams: ["locationId": id])
                    return answer.data
                }
            }
            return try await group.reduce(into: []) { $0.append($1) }.sorted { $0.locationId < $1.locationId }
        }
    }
}

/// Four marks, the done ones first.
struct SetupBar: View {
    let setup: StoreSetup

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            ForEach(0..<setup.total, id: \.self) { index in
                Capsule()
                    .fill(index < setup.done ? Color.ds.ok : Color.ds.line)
                    .frame(height: 5)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(setup.countText) listos")
    }
}

private struct SetupButtonLabel: View {
    let title: String
    let isDone: Bool

    var body: some View {
        Text(title)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(isDone ? Color.ds.ink : Color.ds.card)
            .padding(.horizontal, DS.Space.s5)
            .padding(.vertical, DS.Space.s3)
            .background(isDone ? Color.ds.card : Color.ds.ink, in: .capsule)
            .overlay { if isDone { Capsule().strokeBorder(Color.ds.line, lineWidth: 1) } }
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
    }
}

private struct SetupRow<Action: View>: View {
    let row: StoreSetup.Row
    @ViewBuilder let action: Action
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest sizes the button goes below, so the text keeps the width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s3))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Space.s4))
        layout {
            HStack(alignment: .top, spacing: DS.Space.s4) {
                Image(systemName: row.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(row.isDone ? Color.ds.ok : Color.ds.faint)
                    .accessibilityLabel(row.isDone ? "Listo" : "Falta")
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Text(row.detail).foregroundStyle(Color.ds.ink2)
                    if let why = row.why { Text(why).foregroundStyle(Color.ds.muted) }
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            action
        }
        .padding(DS.Space.s5)
    }
}
