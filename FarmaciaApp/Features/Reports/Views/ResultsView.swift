import SwiftUI
import FarmaciaKit

/// Board Resultados: what each store sold, what it cost and what it leaves. A manager gets their
/// store's goods only.
struct ResultsView: View {
    private enum Selection: Hashable {
        case compare
        case store(String)
    }

    private struct LoadKey: Equatable {
        let range: ResultsRange
        let storeIds: [String]
    }

    /// Opens on every store side by side, instead of the session's store.
    let isComparing: Bool
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = ResultsViewModel()
    @State private var period: DashboardPeriod
    /// "Otras fechas"; nil: the period.
    @State private var dates: ClosedRange<Date>?
    @State private var selection: Selection?
    @State private var opened: StoreResult.Detail?

    init(isComparing: Bool = false, period: DashboardPeriod = .thisMonth) {
        self.isComparing = isComparing
        _period = State(initialValue: period)
    }

    private var isGoodsOnly: Bool { ![.owner, .accountant].contains(authManager.currentEmployee?.role) }
    private var range: ResultsRange { dates.map { .dates($0.lowerBound, $0.upperBound) } ?? .period(period) }
    private var isCurrent: Bool { viewModel.range?.hasSameDays(as: range) ?? false }

    /// The stores this person may read, the session's first.
    private var stores: [SessionLocation] {
        let current = authManager.currentLocation
        guard !isGoodsOnly else { return current.map { [$0] } ?? [] }
        let others = authManager.availableLocations.filter {
            $0.id != current?.id && (authManager.isOwner || [.owner, .accountant].contains($0.role))
        }
        return (current.map { [$0] } ?? []) + others
    }

    private var shown: Selection {
        if let selection { return selection }
        return isComparing && stores.count > 1 ? .compare : .store(stores.first?.id ?? "")
    }

    private var intro: String {
        guard let name = stores.first?.name else { return "" }
        if isGoodsOnly { return "Lo que vende \(name) y lo que gana en la mercancía. Gastos y lo que deja la sucursal los ven el dueño y el contador." }
        return "Lo que vendió \(stores.count > 1 ? "cada sucursal" : name), lo que le costó y lo que le deja."
    }

    var body: some View {
        AlertListScreen(title: "Resultados", intro: intro, reload: load) {
            if let note = viewModel.refresh.note(time: { $0.formatted(date: .omitted, time: .shortened) }), hasFigures {
                StatusLabel(note, tone: .caution)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            datesBar
            if stores.count > 1 { storePicker }
            if !isCurrent || (!hasFigures && !viewModel.refresh.hasFailed) {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Space.s7)
            } else if !hasFigures {
                AlertFailure()
            } else {
                figures
            }
        }
        .navigationDestination(item: $opened) { detail in
            ResultDetailView(kind: detail, stores: detailStores, storeId: detailStoreId, range: range, rangeText: rangeText)
        }
        .task(id: LoadKey(range: range, storeIds: stores.map(\.id))) { await load() }
    }

    private func load() async {
        await viewModel.load(range: range, storeIds: stores.map(\.id), isGoodsOnly: isGoodsOnly)
    }

    private var hasFigures: Bool {
        if isGoodsOnly { return viewModel.goods != nil }
        return switch shown {
        case .compare: !viewModel.stores.isEmpty
        case .store(let id): viewModel.stores[id] != nil
        }
    }

    // MARK: Detail

    /// In a store's view, only that store; in Comparar, the ones that loaded.
    private var detailStores: [ResultDetailView.Store] {
        stores.compactMap { store in
            if case .store(let id) = shown, id != store.id { return nil }
            let result = isGoodsOnly ? viewModel.goods.flatMap { StoreResult(goods: $0.sales, merma: $0.shrinkage) }
                : viewModel.stores[store.id].map(StoreResult.init)
            return result.map { .init(id: store.id, name: store.name, result: $0) }
        }
    }

    private var detailStoreId: String { detailStores.first?.id ?? "" }

    private var rangeText: String {
        guard let dates else { return PeriodLabel(period).text }
        return "\(DisplayDate.day(dates.lowerBound)) – \(DisplayDate.day(dates.upperBound))"
    }

    // MARK: Dates and store

    @ViewBuilder private var datesBar: some View {
        if let dates {
            VStack(spacing: DS.Space.s3) {
                DatePicker("Desde", selection: Binding(get: { dates.lowerBound }, set: { self.dates = $0...max($0, dates.upperBound) }),
                           in: ...Date(), displayedComponents: .date)
                DatePicker("Hasta", selection: Binding(get: { dates.upperBound }, set: { self.dates = min($0, dates.lowerBound)...$0 }),
                           in: ...Date(), displayedComponents: .date)
            }
            .font(.subheadline)
            .padding(DS.Space.s5)
            .dsCardBackground()
            .padding(.top, DS.Space.s5)
            datesButton("Volver a día, semana, mes y año", systemImage: "arrow.uturn.backward") { self.dates = nil }
        } else {
            PeriodStrip(period: $period)
            datesButton("Otras fechas", systemImage: "calendar") {
                let (first, last) = period.dates()
                dates = first...last
            }
        }
    }

    private func datesButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(Tone.info.color)
            .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
    }

    @ViewBuilder private var storePicker: some View {
        let picker = Picker("Sucursal", selection: Binding(get: { shown }, set: { selection = $0 })) {
            Text("Comparar").tag(Selection.compare)
            ForEach(stores) { Text(PayrollEntry.shortStore($0.name)).tag(Selection.store($0.id)) }
        }
        if stores.count > 3 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    // MARK: Figures

    @ViewBuilder private var figures: some View {
        if isGoodsOnly {
            if let goods = viewModel.goods, let store = stores.first { goodsView(StoreResult(goods: goods.sales, merma: goods.shrinkage), store: store) }
        } else if case .store(let id) = shown {
            if let report = viewModel.stores[id], let store = stores.first(where: { $0.id == id }) { storeView(report, store: store) }
            businessView
            unpaidView([(nil, viewModel.stores[id]?.pendingExpenses)])
        } else {
            compareView
            businessView
            unpaidView(stores.map { ($0.name, viewModel.stores[$0.id]?.pendingExpenses) }
                + [("Gastos generales", viewModel.business?.pendingExpenses?.general)])
        }
        ResultsFootnote(text: "Cómo se cuenta: ventas menos devoluciones; el costo es el de los lotes que se vendieron; "
            + "la mercancía que se traspasa o se abre no cuenta como merma.")
    }

    private func goodsView(_ result: StoreResult?, store: SessionLocation) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let result {
                ResultsReadingCard(reads: ResultsReading.store(.init(name: PayrollEntry.shortStore(store.name), result: result), month: nil))
                ResultLinesCard(lines: result.lines(seesMermaDetail: true)) { opened = $0 }
            }
        }
    }

    private func storeView(_ report: ProfitLossReport, store: SessionLocation) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ResultsReadingCard(reads: ResultsReading.store(reading(store, report), month: range.month()))
            ResultLinesCard(lines: StoreResult(report).lines(seesMermaDetail: authManager.isOwner)) { opened = $0 }
        }
    }

    @ViewBuilder private var compareView: some View {
        let general = StoreMonthResult.amount(viewModel.business?.operatingExpenses.general?.total)
        // Without the general expenses the sentence about the business would be wrong.
        if let business = viewModel.business {
            ResultsReadingCard(reads: ResultsReading.compare(stores.map { reading($0, viewModel.stores[$0.id]) }, general: general,
                                                              netProfit: StoreMonthResult.amount(business.netProfit.amount), month: range.month()))
        }
        ResultsComparisonCard(names: stores.map { PayrollEntry.shortStore($0.name) },
                              rows: StoreResult.compare(stores.map { viewModel.stores[$0.id].map(StoreResult.init) },
                                                        seesMermaDetail: authManager.isOwner)) { opened = $0 }
        let missing = stores.filter { viewModel.stores[$0.id] == nil && viewModel.failedStores.contains($0.id) }
        if !missing.isEmpty {
            RetryNote(text: "No se pudo leer \(missing.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "es_MX")))).") { Task { await load() } }
        }
        ResultsFootnote(text: "El % es sobre las ventas de cada sucursal, para comparar aunque una venda más. Toca un renglón para ver qué hay detrás.")
    }

    private func reading(_ store: SessionLocation, _ report: ProfitLossReport?) -> ResultsReading.Store {
        .init(name: PayrollEntry.shortStore(store.name), result: report.map(StoreResult.init), unpaid: report?.pendingExpenses?.unpaid)
    }

    @ViewBuilder private var businessView: some View {
        if let business = viewModel.business {
            BusinessCard(netProfit: StoreMonthResult.amount(business.netProfit.amount),
                         general: StoreMonthResult.amount(business.operatingExpenses.general?.total))
        }
    }

    @ViewBuilder private func unpaidView(_ groups: [(name: String?, bills: PendingBills?)]) -> some View {
        let groups = groups.compactMap { group in group.bills.flatMap { $0.items.isEmpty ? nil : (name: group.name, bills: $0) } }
        if let month = range.month(), let heading = PendingBills.heading(groups.map(\.bills), month: month) {
            UnpaidCard(heading: heading, month: month, groups: groups) { Task { await load() } }
        }
    }
}

extension StoreResult {
    init(_ report: ProfitLossReport) {
        self.init(revenue: report.revenue, costOfSales: report.costOfGoodsSold, expenses: report.operatingExpenses)
    }
}
