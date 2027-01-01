import SwiftUI
import FarmaciaKit

/// Inicio (board Inicio): the month so far at the session's store. The server decides what each
/// role gets; a figure that doesn't come isn't drawn.
struct InicioView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var viewModel = InicioViewModel()
    @State private var period = DashboardPeriod.thisMonth
    @State private var label = PeriodLabel(.thisMonth)
    @State private var showsHelp = false
    /// Ajustes, "Inicio empieza en".
    @AppStorage("inicio.periodo") private var opening = DashboardPeriod.default.grain

    init() {
        let start = _opening.wrappedValue.current
        _period = State(initialValue: start)
        _label = State(initialValue: PeriodLabel(start))
    }

    private var storeName: String { authManager.currentLocation?.name ?? "la sucursal" }
    private var canViewProfit: Bool { [.owner, .accountant].contains(authManager.currentEmployee?.role) }
    /// The receiving and merma reports: the server refuses the accountant.
    private var canOpenStockReports: Bool { authManager.isOwner || authManager.isManager }

    var body: some View {
        NavigationStack {
            AlertListScreen(title: "Inicio", intro: label.intro, reload: load) {
                if report != nil || viewModel.inventory != nil { staleNote }
                if let setup = viewModel.setup, setup.isPending { setupCard(setup) }
                PeriodStrip(period: $period)
                if let report {
                    results(StoreMonthResult(report))
                    if let profit = viewModel.businessProfit { business(profit) }
                    if canOpenStockReports { stockReports(report) }
                } else if viewModel.refresh.hasFailed {
                    AlertFailure()
                } else {
                    SkeletonCard(rows: 5, hasFigure: true)
                        .padding(.top, DS.Space.s5)
                }
                if let inventory = viewModel.inventory, let value = StockValueSummary(inventory, lots: viewModel.lots) { stockValue(value) }
            }
            .storeSwitcherToolbar()
            .task(id: LoadKey(locationId: authManager.currentLocation?.id, period: period)) { await load() }
            // Back from the background the month moved on: more sales, maybe another day.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await load() } }
            }
            .onChange(of: opening) { period = opening.current }
            .sheet(isPresented: $showsHelp) {
                if let report {
                    ResultHelpView(storeName: storeName, through: label.text, result: StoreMonthResult(report))
                }
            }
        }
    }

    /// Nil from the tap on another period until its own figures arrive.
    private var report: DashboardReport? { viewModel.period == period ? viewModel.report : nil }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        label = PeriodLabel(period)
        await viewModel.load(locationId: locationId, period: period, canViewCosts: authManager.canViewCosts,
                             canViewProfit: canViewProfit, isOwner: authManager.isOwner)
    }

    @ViewBuilder private var staleNote: some View {
        if let note = viewModel.refresh.note(time: { $0.formatted(date: .omitted, time: .shortened) }) {
            StatusLabel(note, tone: .caution)
                .font(.caption)
                .padding(.top, DS.Space.s4)
        }
    }

    private func setupCard(_ setup: StoreSetup) -> some View {
        NavigationLink { StoreSetupView() } label: {
            VStack(spacing: 0) {
                LinkRow(title: "Configurar \(storeName)", figure: setup.countText)
                SetupBar(setup: setup)
                    .padding([.horizontal, .bottom], DS.Space.s5)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
    }

    private func header(_ title: String) -> some View {
        SectionHeader(title)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s3)
    }

    // MARK: Resultados

    private func results(_ result: StoreMonthResult) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let leaves = result.leaves {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2)) : AnyLayout(HStackLayout())
                    layout {
                        Text("Lo que deja \(storeName)")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.ds.ink2)
                        Spacer(minLength: DS.Space.s3)
                        Button { showsHelp = true } label: { InkLinkLabel(text: "¿Cómo funciona?").font(.caption) }
                            .buttonStyle(.plain)
                    }
                    BigFigure(text: leaves.text, color: leaves.tone == .neutral ? Color.ds.ink : leaves.tone.color, note: result.perHundred)
                }
                .padding(DS.Space.s5)
                CardRule().padding(.horizontal, DS.Space.s5)
            }
            ForEach(result.rows, id: \.label) { row in
                if row != result.rows.first { CardRule().padding(.horizontal, DS.Space.s5) }
                ResultRow(row: row, hasShares: result.rows.contains { $0.percent != nil })
            }
            if result.leaves != nil {
                if let month = label.unpaidMonth, let note = viewModel.unpaid?.note(storeName: storeName, monthName: month) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.ink2)
                        .padding(DS.Space.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
                        .padding([.horizontal, .bottom], DS.Space.s5)
                }
                CardRule()
                NavigationLink { ResultsView(period: period) } label: { LinkRow(title: "Ver resultados") }
                    .buttonStyle(.plain)
            }
        }
        .dsCardBackground()
    }

    private func business(_ profit: String) -> some View {
        NavigationLink { ResultsView(isComparing: true, period: period) } label: {
            LinkRow(title: "Ganancia del negocio", detail: "Todas las sucursales, después de gastos generales", figure: StoreMonthResult.pesos(profit))
        }
        .buttonStyle(.plain)
        .dsCardBackground()
        .padding(.top, DS.Space.s4)
    }

    // MARK: Valor del inventario

    @ViewBuilder private func stockValue(_ value: StockValueSummary) -> some View {
        header("Valor del inventario · hoy")
        VStack(alignment: .leading, spacing: 0) {
            BigFigure(text: value.total, color: Color.ds.ink, note: value.units)
                .padding(DS.Space.s5)
            ForEach(value.rows, id: \.label) { row in
                CardRule().padding(.horizontal, DS.Space.s5)
                HStack(spacing: DS.Space.s4) {
                    Circle()
                        .fill(row.dot == .neutral ? Color.ds.faint : row.dot.color)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(row.label).foregroundStyle(Color.ds.ink2)
                    Spacer(minLength: DS.Space.s4)
                    Text(row.amount)
                        .monospaced()
                        .foregroundStyle(row.dot == .critical ? row.dot.color : Color.ds.ink)
                }
                .font(.subheadline)
                .padding(DS.Space.s5)
                .accessibilityElement(children: .combine)
            }
            CardRule()
            NavigationLink { ValuationReportView() } label: { LinkRow(title: "Ver valor del inventario") }
                .buttonStyle(.plain)
        }
        .dsCardBackground()
    }

    // MARK: Recepciones, merma y horas pico

    @ViewBuilder private func stockReports(_ report: DashboardReport) -> some View {
        header(period.displayName)
        VStack(spacing: 0) {
            NavigationLink { ReceivingSummaryReportView(period: period) } label: {
                LinkRow(title: "Recepciones",
                        detail: report.receivings.totalReceivings == 1 ? "1 recepción de proveedores" : "\(report.receivings.totalReceivings.formatted()) recepciones de proveedores",
                        figure: report.receivings.totalCost.map(StoreMonthResult.pesos))
            }
            if let store = authManager.currentLocation, let result = StoreResult(goods: report.sales, merma: report.shrinkage) {
                CardRule()
                NavigationLink {
                    ResultDetailView(kind: .merma, stores: [.init(id: store.id, name: store.name, result: result)], storeId: store.id,
                                     range: .period(period), rangeText: label.text)
                } label: {
                    LinkRow(title: "Merma", detail: "Vencido, dañado y faltantes", figure: StoreMonthResult(report).merma)
                }
            }
            CardRule()
            NavigationLink { BusyHoursReportView() } label: {
                LinkRow(title: "Horas pico", detail: "Cuándo se vende más, en los últimos 90 días")
            }
        }
        .buttonStyle(.plain)
        .dsCardBackground()
    }

    private struct LoadKey: Equatable {
        let locationId: String?
        let period: DashboardPeriod
    }
}
