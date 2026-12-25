import SwiftUI
import FarmaciaKit

/// Board Recepciones: what arrived from suppliers and what it cost. Owner: each store and all of them
/// together; manager: their store.
struct ReceivingSummaryReportView: View {
    private enum Grouping: String, CaseIterable {
        case supplier = "Por proveedor", product = "Por producto"
    }

    private struct LoadKey: Equatable {
        let range: ResultsRange
        let scopes: [String]
    }

    private struct ProductLink: Hashable {
        let id: String
        let name: String
    }

    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = PurchasesViewModel()
    @State private var period: DashboardPeriod
    /// "Otras fechas"; nil: the period.
    @State private var dates: ClosedRange<Date>?
    /// A store's id, or `PurchasesViewModel.business`; nil: the session's store.
    @State private var selection: String?
    @State private var grouping = Grouping.supplier
    @State private var showsAllProducts = false
    @State private var opened: ProductLink?

    /// Inicio passes its own period, so both show the same figures.
    init(period: DashboardPeriod = .thisMonth) {
        _period = State(initialValue: period)
    }

    private var range: ResultsRange { dates.map { .dates($0.lowerBound, $0.upperBound) } ?? .period(period) }
    private var isCurrent: Bool { viewModel.range?.hasSameDays(as: range) ?? false }

    /// The stores this person may read, the session's first.
    private var stores: [SessionLocation] {
        let current = authManager.currentLocation
        let others = authManager.isOwner ? authManager.availableLocations.filter { $0.id != current?.id } : []
        return (current.map { [$0] } ?? []) + others
    }

    private var scopes: [String] { stores.map(\.id) + (stores.count > 1 ? [PurchasesViewModel.business] : []) }
    private var shown: String { selection ?? stores.first?.id ?? "" }
    private var purchases: Purchases? { isCurrent ? viewModel.purchases[shown] : nil }

    /// A product's lots are the session store's: another store's figures open nothing.
    private var opensProducts: Bool { shown == authManager.currentLocation?.id }

    var body: some View {
        AlertListScreen(title: "Recepciones", intro: "Lo que llegó de proveedores y cuánto costó.", reload: load) {
            if purchases != nil, let note = viewModel.refresh.note(time: { $0.formatted(date: .omitted, time: .shortened) }) {
                StatusLabel(note, tone: .caution)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            ReportDatesBar(period: $period, dates: $dates)
            if stores.count > 1 { storePicker }
            if let purchases {
                figures(purchases)
            } else if isCurrent && viewModel.refresh.hasFailed {
                AlertFailure()
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Space.s7)
            }
        }
        .navigationDestination(item: $opened) { AlertProductDestination(productId: $0.id, name: $0.name) }
        .onChange(of: shown) { showsAllProducts = false }
        .onChange(of: range) { showsAllProducts = false }
        .task(id: LoadKey(range: range, scopes: scopes)) { await load() }
    }

    private func load() async {
        await viewModel.load(range: range, scopes: scopes)
    }

    @ViewBuilder private var storePicker: some View {
        let picker = Picker("Sucursal", selection: Binding(get: { shown }, set: { selection = $0 })) {
            ForEach(stores) { Text(PayrollEntry.shortStore($0.name)).tag($0.id) }
            Text(stores.count == 2 ? "Las dos" : "Todas").tag(PurchasesViewModel.business)
        }
        if stores.count > 2 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    // MARK: Figures

    @ViewBuilder private func figures(_ purchases: Purchases) -> some View {
        if purchases.isEmpty {
            ContentUnavailableView("Sin recepciones", systemImage: "shippingbox",
                                   description: Text("No llegó nada de proveedores en estas fechas."))
        } else {
            totals(purchases)
            Picker("Agrupar", selection: $grouping) {
                ForEach(Grouping.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding(.top, DS.Space.s6)
            SectionHeader(grouping == .supplier ? "Por proveedor · de más a menos" : "Productos con más compra")
            // A year of every store is hundreds of products.
            LazyVStack(spacing: 0) {
                switch grouping {
                case .supplier: suppliers(purchases)
                case .product: products(purchases)
                }
            }
            .dsCardBackground()
        }
        Text("Solo compras a proveedores: los traspasos entre sucursales no cuentan aquí. Lo comprado no es gasto del mes; cuenta como costo cuando se vende (en Resultados).")
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
            .padding(.top, DS.Space.s5)
    }

    private func totals(_ purchases: Purchases) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: DS.Space.s5) { totalItems(purchases) }
            VStack(alignment: .leading, spacing: DS.Space.s5) { totalItems(purchases) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
    }

    @ViewBuilder private func totalItems(_ purchases: Purchases) -> some View {
        total("Costo", StoreMonthResult.pesos(purchases.cost))
        total("Piezas", purchases.pieces.formatted())
        total("Recepciones", purchases.receivings.formatted())
    }

    private func total(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            CapLabel(label)
            Text(value)
                .font(.title3)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(Color.ds.ink)
        }
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func suppliers(_ purchases: Purchases) -> some View {
        ForEach(purchases.suppliers) { supplier in
            if supplier.id != purchases.suppliers.first?.id { CardRule() }
            row(supplier.name, detail: supplier.detail, cost: supplier.cost, share: supplier.share)
        }
    }

    @ViewBuilder private func products(_ purchases: Purchases) -> some View {
        ForEach(showsAllProducts ? purchases.products : purchases.top) { product in
            if product.id != purchases.products.first?.id { CardRule() }
            let content = row(product.name, detail: product.detail, cost: product.cost, share: product.share, isOpenable: opensProducts)
            if opensProducts {
                Button { opened = ProductLink(id: product.id, name: product.name) } label: { content }.buttonStyle(.plain)
            } else {
                content
            }
        }
        if !showsAllProducts, let rest = purchases.rest {
            CardRule()
            Button { showsAllProducts = true } label: {
                HStack(spacing: DS.Space.s4) {
                    Text(rest.label).foregroundStyle(Tone.info.color)
                    Spacer(minLength: DS.Space.s4)
                    Text(StoreMonthResult.pesos(rest.cost))
                        .monospacedDigit()
                        .fixedSize()
                        .foregroundStyle(Color.ds.muted)
                }
                .font(.subheadline)
                .padding(DS.Space.s5)
                .frame(minHeight: DS.minTapSize)
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Muestra todos los productos")
        }
    }

    private func row(_ name: String, detail: String, cost: Decimal, share: Double, isOpenable: Bool = false) -> some View {
        HStack(spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: DS.Space.s4)
                    Text(StoreMonthResult.pesos(cost))
                        .monospacedDigit()
                        .fixedSize()
                }
                .font(.subheadline)
                .foregroundStyle(Color.ds.ink)
                ShareBar(share: share, color: Color.ds.ink2)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .multilineTextAlignment(.leading)
            }
            if isOpenable { AlertChevron() }
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
