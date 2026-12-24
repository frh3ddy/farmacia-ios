import SwiftUI
import FarmaciaKit

/// Inicio (board Inicio): the month so far at the session's store. The server decides what each
/// role gets; a figure that doesn't come isn't drawn.
struct InicioView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel = InicioViewModel()
    @State private var month = MonthSoFar()
    @State private var showsHelp = false

    private var storeName: String { authManager.currentLocation?.name ?? "la sucursal" }
    private var canViewProfit: Bool { [.owner, .accountant].contains(authManager.currentEmployee?.role) }
    /// The receiving and merma reports: the server refuses the accountant.
    private var canOpenStockReports: Bool { authManager.isOwner || authManager.isManager }

    var body: some View {
        NavigationStack {
            AlertListScreen(title: "Inicio", intro: month.intro, reload: load) {
                if let report = viewModel.report {
                    staleNote
                    if let setup = viewModel.setup, setup.isPending { setupCard(setup) }
                    results(StoreMonthResult(report))
                    if let profit = viewModel.businessProfit { business(profit) }
                    if let value = StockValueSummary(report.inventory, lots: viewModel.lots) { stockValue(value) }
                    if authManager.canViewCosts { thisMonth(report) }
                } else if viewModel.refresh.hasFailed {
                    AlertFailure()
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Space.s7)
                }
            }
            .storeSwitcherToolbar()
            .task(id: authManager.currentLocation?.id) { await load() }
            // Back from the background the month moved on: more sales, maybe another day.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await load() } }
            }
            .sheet(isPresented: $showsHelp) {
                if let report = viewModel.report {
                    ResultHelpView(storeName: storeName, through: month.through, result: StoreMonthResult(report))
                }
            }
        }
    }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        month = MonthSoFar()
        await viewModel.load(locationId: locationId, canViewCosts: authManager.canViewCosts, canViewProfit: canViewProfit,
                             isOwner: authManager.isOwner)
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

    @ViewBuilder private func results(_ result: StoreMonthResult) -> some View {
        HStack {
            SectionHeader("Resultados · \(month.name)")
            if result.leaves != nil {
                Button("¿Cómo funciona?") { showsHelp = true }
                    .font(.caption)
                    .fontWeight(.semibold)
                    .frame(minHeight: DS.minTapSize)
            }
        }
        .padding(.top, DS.Space.s4)

        VStack(alignment: .leading, spacing: 0) {
            if let leaves = result.leaves {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text("Lo que deja \(storeName)")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink2)
                    BigFigure(text: leaves.text, color: leaves.tone == .neutral ? Color.ds.ink : leaves.tone.color, note: result.perHundred)
                }
                .padding(DS.Space.s5)
                CardRule().padding(.horizontal, DS.Space.s5)
            }
            ForEach(result.rows, id: \.label) { row in
                if row != result.rows.first { CardRule().padding(.horizontal, DS.Space.s5) }
                ResultRow(row: row)
            }
            if result.leaves != nil {
                if let note = viewModel.unpaid?.note(storeName: storeName, monthName: month.name) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.ink2)
                        .padding(DS.Space.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
                        .padding([.horizontal, .bottom], DS.Space.s5)
                }
                CardRule()
                NavigationLink { ProfitLossReportView() } label: { LinkRow(title: "Ver resultados") }
                    .buttonStyle(.plain)
            }
        }
        .dsCardBackground()
    }

    private func business(_ profit: String) -> some View {
        NavigationLink { ProfitLossReportView(isWholeBusiness: true) } label: {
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
                        .monospacedDigit()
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

    // MARK: Este mes

    @ViewBuilder private func thisMonth(_ report: DashboardReport) -> some View {
        if canOpenStockReports {
            header("Este mes")
            VStack(spacing: 0) {
                NavigationLink { ReceivingSummaryReportView() } label: {
                    LinkRow(title: "Recepciones",
                            detail: report.receivings.totalReceivings == 1 ? "1 recepción de proveedores" : "\(report.receivings.totalReceivings.formatted()) recepciones de proveedores",
                            figure: report.receivings.totalCost.map(StoreMonthResult.pesos))
                }
                CardRule()
                NavigationLink { AdjustmentImpactReportView() } label: {
                    LinkRow(title: "Merma", detail: "Vencido, dañado y faltantes", figure: StoreMonthResult(report).merma)
                }
                CardRule()
                NavigationLink { BusyHoursReportView() } label: {
                    LinkRow(title: "Horas pico", detail: "Cuándo se vende más, por día y hora")
                }
            }
            .buttonStyle(.plain)
            .dsCardBackground()
        }
    }
}
