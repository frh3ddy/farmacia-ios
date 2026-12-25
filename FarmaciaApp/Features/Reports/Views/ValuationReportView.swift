import SwiftUI
import FarmaciaKit

/// Board Valuación: what the stock on the shelves cost. Opens on the session's store; only the owner
/// can put the stores together.
struct ValuationReportView: View {
    private enum Selection: Hashable {
        case store(String)
        case business
    }

    private enum Destination: Hashable {
        case expiry
        case product(id: String, name: String)
    }

    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = StockValueViewModel()
    @StateObject private var alerts = AlertsViewModel()
    @State private var selection: Selection?
    @State private var opened: Destination?

    /// The stores this person may read, the session's first.
    private var stores: [SessionLocation] {
        let current = authManager.currentLocation
        guard [.owner, .accountant].contains(authManager.currentEmployee?.role) else { return current.map { [$0] } ?? [] }
        let others = authManager.availableLocations.filter {
            $0.id != current?.id && (authManager.isOwner || [.owner, .accountant].contains($0.role))
        }
        return (current.map { [$0] } ?? []) + others
    }

    private var hasBusiness: Bool { authManager.isOwner && stores.count > 1 }
    private var shown: Selection { selection ?? .store(stores.first?.id ?? "") }

    private var stock: StockValue? {
        switch shown {
        case .store(let id): viewModel.stores[id]
        case .business: viewModel.business
        }
    }

    /// Alertas and a product's lots are the session store's: another store's figures open nothing.
    private var opensDetails: Bool { shown == .store(authManager.currentLocation?.id ?? "") }

    var body: some View {
        AlertListScreen(title: "Valor del inventario",
                        intro: "Cuánto costó lo que hay hoy en los estantes, a precio de compra de cada lote.",
                        reload: load) {
            if stock != nil, let note = viewModel.refresh.note(time: { $0.formatted(date: .omitted, time: .shortened) }) {
                StatusLabel(note, tone: .caution)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            if stores.count > 1 { storePicker.padding(.top, DS.Space.s5) }
            if let stock {
                figures(stock)
            } else if viewModel.refresh.hasFailed {
                AlertFailure()
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Space.s7)
            }
        }
        .navigationDestination(item: $opened) { destination in
            switch destination {
            case .expiry: ExpiryAlertsView(viewModel: alerts, reload: loadAlerts)
            case .product(let id, let name): AlertProductDestination(productId: id, name: name)
            }
        }
        .task(id: stores.map(\.id)) { await load() }
    }

    private func load() async {
        await viewModel.load(storeIds: stores.map(\.id), includesBusiness: hasBusiness)
    }

    private func loadAlerts() async {
        guard let store = authManager.currentLocation?.id else { return }
        await alerts.load(locationId: store, canViewCosts: true, isManager: authManager.isManager)
    }

    @ViewBuilder private var storePicker: some View {
        let picker = Picker("Sucursal", selection: Binding(get: { shown }, set: { selection = $0 })) {
            ForEach(stores) { Text(PayrollEntry.shortStore($0.name)).tag(Selection.store($0.id)) }
            if hasBusiness { Text(stores.count == 2 ? "Las dos" : "Todas").tag(Selection.business) }
        }
        if stores.count > 2 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    // MARK: Figures

    @ViewBuilder private func figures(_ stock: StockValue) -> some View {
        totalCard(stock)
        if stock.units == 0 {
            ContentUnavailableView("Sin existencias", systemImage: "shippingbox")
        } else {
            section("Por vencer") { expiryRows(stock) }
            if !stock.ages.isEmpty { section("Desde cuándo está") { ages(stock.ages) } }
            section("Lo que más vale") { products(stock) }
            Text("Es dinero invertido, no ganancia: cuenta como costo hasta que se vende.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .padding(.top, DS.Space.s5)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            SectionHeader(title)
            VStack(spacing: 0) { content() }
                .dsCardBackground()
        }
        .padding(.top, DS.Space.s6)
    }

    private func totalCard(_ stock: StockValue) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                // With the switch above, the store is already named.
                if stores.count == 1, let name = stores.first?.name { CapLabel(name) }
                Text(StoreMonthResult.pesos(stock.total))
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(Color.ds.ink)
                Text(stock.subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            .padding(DS.Space.s5)
            .accessibilityElement(children: .combine)
            if shown == .business {
                ForEach(stores) { store in
                    splitRow(store.name, viewModel.stores[store.id]?.onHand)
                }
                if let others = stock.otherStores(besides: stores.map { viewModel.stores[$0.id]?.onHand }) {
                    splitRow("Otras sucursales", others)
                }
                splitRow("En camino entre sucursales", stock.inTransit ?? 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
    }

    @ViewBuilder private func splitRow(_ label: String, _ value: Decimal?) -> some View {
        CardRule()
        HStack {
            Text(label).foregroundStyle(Color.ds.ink2)
            Spacer(minLength: DS.Space.s4)
            Text(value.map(StoreMonthResult.pesos) ?? "No cargó")
                .fixedSize()
                .monospacedDigit()
                .foregroundStyle(value == nil ? Color.ds.muted : Color.ds.ink)
        }
        .font(.subheadline)
        .padding(DS.Space.s5)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func expiryRows(_ stock: StockValue) -> some View {
        expiryRow("Ya vencido", stock.expired, hint: "sácalo del estante y regístralo como merma", tone: .critical)
        CardRule()
        expiryRow("Vence en los próximos \(Expiry.warningDays) días", stock.soon, hint: nil, tone: .caution)
    }

    private func expiryRow(_ title: String, _ part: StockValue.Part, hint: String?, tone: Tone) -> some View {
        let count = part.products == 1 ? "1 producto" : "\(part.products.formatted()) productos"
        let isEmpty = part.products == 0
        return row(title, detail: isEmpty ? "Nada" : [count, hint].compactMap { $0 }.joined(separator: " · "),
                   value: part.value, dot: isEmpty ? Color.ds.faint : tone.color,
                   valueColor: tone == .critical && !isEmpty ? tone.color : Color.ds.ink,
                   opens: isEmpty ? nil : .expiry)
    }

    @ViewBuilder private func ages(_ ages: [StockValue.Age]) -> some View {
        let colors = [Tone.positive.color, Color.ds.ink2, Color.ds.faint, Tone.caution.color]
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            GeometryReader { space in
                let gaps = CGFloat(max(0, ages.count { $0.share > 0 } - 1)) * 2
                HStack(spacing: 2) {
                    ForEach(Array(zip(ages, colors)), id: \.0.id) { age, color in
                        if age.share > 0 { color.frame(width: max(2, (space.size.width - gaps) * age.share)) }
                    }
                }
            }
            .frame(height: 12)
            .clipShape(.capsule)
            .accessibilityHidden(true)
            ForEach(Array(zip(ages, colors)), id: \.0.id) { age, color in
                HStack(spacing: DS.Space.s4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(age.label).foregroundStyle(Color.ds.ink2)
                    Spacer(minLength: DS.Space.s3)
                    Text(age.percent)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                    Text(StoreMonthResult.pesos(age.value))
                        .foregroundStyle(Color.ds.ink)
                        .frame(minWidth: 84, alignment: .trailing)
                        .fixedSize()
                }
                .font(.subheadline)
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
            Text("Días desde que llegó cada lote a la farmacia; lo traspasado conserva su fecha de llegada.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
        .padding(DS.Space.s5)
    }

    @ViewBuilder private func products(_ stock: StockValue) -> some View {
        ForEach(stock.top) { product in
            if product.id != stock.top.first?.id { CardRule() }
            row(product.name, detail: product.subtitle, value: product.value,
                opens: .product(id: product.id, name: product.name))
        }
        if let rest = stock.rest {
            CardRule()
            HStack {
                Text(rest.products == 1 ? "y 1 producto más" : "y \(rest.products.formatted()) productos más")
                Spacer(minLength: DS.Space.s4)
                Text(StoreMonthResult.pesos(rest.value)).monospacedDigit().fixedSize()
            }
            .font(.subheadline)
            .foregroundStyle(Color.ds.muted)
            .padding(DS.Space.s5)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func row(_ title: String, detail: String, value: Decimal, dot: Color? = nil,
                     valueColor: Color = Color.ds.ink, opens: Destination?) -> some View {
        let isOpenable = opensDetails && opens != nil
        let content = HStack(spacing: DS.Space.s4) {
            if let dot {
                Circle().fill(dot).frame(width: 8, height: 8).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.ink)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: DS.Space.s4)
            Text(StoreMonthResult.pesos(value))
                .fixedSize()
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(valueColor)
            if isOpenable { AlertChevron() }
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        if isOpenable {
            Button { opened = opens } label: { content }.buttonStyle(.plain)
        } else {
            content
        }
    }
}
