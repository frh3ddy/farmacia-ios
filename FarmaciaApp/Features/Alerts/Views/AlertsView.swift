import SwiftUI
import FarmaciaKit

/// Alertas (board `Alertas`): what needs attention at this store. Each row pushes its list.
struct AlertsView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = AlertsViewModel()

    private var locationId: String? { authManager.currentLocation?.id }
    private var canViewCosts: Bool { authManager.canViewCosts }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Lo que pide atención hoy. Los productos que se venden poco no alertan.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                    attention
                    if authManager.isManager { suggestions }
                    if canViewCosts { stalledMoney }
                    paused
                }
                .padding(.horizontal, DS.Space.s6)
                .padding(.bottom, DS.Space.s7)
            }
            .background(Color.ds.paper)
            .pullToRefresh { await load() }
            .navigationTitle("Alertas")
            .storeSwitcherToolbar()
            .navigationDestination(for: AlertsOverview.List.self) { list in
                switch list {
                case .missing: AlertProductsView(title: list.title, intro: "Se venden seguido y se acabaron o están por acabarse. Primero los que más ventas pierden.", lists: [.out, .low])
                case .lowMargin: AlertProductsView(title: list.title, intro: "Ganan menos de lo que pide la sucursal, con el costo promedio de lo que tienes. Cambia el precio desde el producto.", lists: [.lowMargin])
                case .paused: AlertProductsView(title: list.title, intro: "No alertan en esta sucursal. Se reanudan solos al recibir mercancía, o desde el producto con Reanudar.", lists: [.paused])
                case .order: PurchaseNeedsView()
                case .suggestions: PauseSuggestionsView()
                case .expiry: ExpiryAlertsView(viewModel: viewModel, reload: load)
                case .stalled: StalledMoneyView(viewModel: viewModel, reload: load)
                }
            }
            .task(id: locationId) { await load() }
        }
    }

    private func load() async {
        guard let locationId else { return }
        await viewModel.load(locationId: locationId, canViewCosts: canViewCosts, isManager: authManager.isManager)
    }

    // MARK: - Por atender

    @ViewBuilder
    private var attention: some View {
        let needs = authManager.isManager ? viewModel.needs : nil
        let rows = AlertsOverview.rows(counts: viewModel.counts, expiry: viewModel.expiry, needs: needs, canViewCosts: canViewCosts)
        if AlertsOverview.isAllClear(counts: viewModel.counts, expiry: viewModel.expiry, stalled: viewModel.stalled, needs: needs, canViewCosts: canViewCosts) {
            ContentUnavailableView("Todo en orden", systemImage: "checkmark.circle", description: Text("No hay alertas de inventario en este momento."))
                .padding(.vertical, DS.Space.s7)
        } else if !rows.isEmpty {
            SectionHeader("Por atender")
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    if row.opens {
                        NavigationLink(value: row.list) { overviewRow(row) }
                            .buttonStyle(.plain)
                    } else {
                        overviewRow(row)
                    }
                }
            }
            .dsCardBackground()
        } else if case .loading = viewModel.counts {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Space.s7)
        }
    }

    private func overviewRow(_ row: AlertsOverview.Row) -> some View {
        AlertOverviewRow(title: row.list.title, detail: row.detail, figure: row.figure, dot: row.tone.color,
                         figureColor: row.list == .missing || row.list == .order ? row.tone.color : Color.ds.ink)
    }

    // MARK: - Para revisar

    @ViewBuilder
    private var suggestions: some View {
        if let count = viewModel.suggestions, count > 0 {
            SectionHeader("Para revisar")
            NavigationLink(value: AlertsOverview.List.suggestions) {
                VStack(alignment: .leading, spacing: 0) {
                    AlertOverviewRow(title: AlertsOverview.List.suggestions.title, detail: "Productos que podrías dejar de vigilar aquí",
                                     figure: count.formatted(), dot: Color.ds.faint, figureColor: Color.ds.ink)
                    Text("Van en orden: primero los que tienen un equivalente que sí se vende, luego los que nadie compra, al final los que se venden poco. Revisa de 50 en 50.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.ink2)
                        .multilineTextAlignment(.leading)
                        .padding(DS.Space.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
                        .padding([.horizontal, .bottom], DS.Space.s5)
                }
            }
            .buttonStyle(.plain)
            .dsCardBackground()
        }
    }

    // MARK: - Dinero detenido

    @ViewBuilder
    private var stalledMoney: some View {
        if let money = viewModel.stalled.value, !money.items.isEmpty {
            CardHeader(title: AlertsOverview.List.stalled.title) {
                if let total = money.total {
                    Text("\(ReportFormat.currency(total)) a costo")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.muted)
                }
            }
            .padding(.horizontal, DS.Space.s1 + 1)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s3)
            VStack(spacing: 0) {
                ForEach(money.items.prefix(2)) { item in
                    if item.id != money.items.first?.id { Divider() }
                    StalledMoneyRow(item: item)
                }
                if money.items.count > 2 {
                    Divider()
                    NavigationLink(value: AlertsOverview.List.stalled) {
                        HStack {
                            Text("Ver todas · \(money.items.count)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Spacer()
                            AlertChevron()
                        }
                        .padding(.horizontal, DS.Space.s5)
                        .frame(minHeight: DS.minTapSize)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .dsCardBackground()
        } else if viewModel.stalled.hasFailed {
            SectionHeader(AlertsOverview.List.stalled.title)
            Text(AlertsOverview.failureText)
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .card()
        }
    }

    // MARK: - Pausados

    @ViewBuilder
    private var paused: some View {
        if let count = viewModel.counts.value?.paused, count > 0 {
            SectionHeader("Sin alertas a propósito")
            NavigationLink(value: AlertsOverview.List.paused) {
                AlertOverviewRow(title: AlertsOverview.List.paused.title, detail: "Se reanudan solos al recibirlos.",
                                 figure: count.formatted(), dot: Color.ds.faint, figureColor: Color.ds.muted)
            }
            .buttonStyle(.plain)
            .dsCardBackground()
        }
    }
}

#Preview {
    AlertsView()
        .environmentObject(AuthManager.shared)
}
