import SwiftUI
import FarmaciaKit

/// A pushed list's frame: intro, cards, and pull to refresh.
struct AlertListScreen<Content: View>: View {
    let title: String
    let intro: String
    let reload: @MainActor () async -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text(intro)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                content
            }
            .padding(.horizontal, DS.Space.s6)
            .padding(.bottom, DS.Space.s7)
        }
        .background(Color.ds.paper)
        .pullToRefresh(reload)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

struct AlertListHeader: View {
    let title: String
    let count: Int

    var body: some View {
        CardHeader(title: title) {
            Text(count.formatted())
                .font(.caption)
                .monospaced()
                .fixedSize() // a long title at large text must not split the number
                .foregroundStyle(Color.ds.muted)
        }
        .padding(.horizontal, DS.Space.s1 + 1)
        .padding(.top, DS.Space.s6)
        .padding(.bottom, DS.Space.s3)
    }
}

struct ExpiryAlertsView: View {
    @ObservedObject var viewModel: AlertsViewModel
    let reload: @MainActor () async -> Void

    var body: some View {
        AlertListScreen(title: AlertsOverview.List.expiry.title, intro: "Lotes con caducidad en esta sucursal. Los que están por retirar no se pueden vender.", reload: reload) {
            if let expiry = viewModel.expiry.value {
                if expiry.productCount == 0 {
                    ContentUnavailableView("Nada vencido ni por vencer", systemImage: "checkmark.circle")
                }
                ForEach(expiry.sections) { ExpiryAlertSection(section: $0) }
            } else if viewModel.expiry.hasFailed {
                AlertFailure()
            }
        }
        // Also on the way back from a product: a lot just written off must not still be listed.
        .task { await reload() }
    }
}

private struct ExpiryAlertSection: View {
    let section: ExpiryAlerts.Section

    var body: some View {
        AlertListHeader(title: section.title, count: section.rows.count)
        Text(section.advice)
            .font(.caption)
            .foregroundStyle(Color.ds.ink2)
            .padding(.horizontal, DS.Space.s1 + 1)
            .padding(.bottom, DS.Space.s3)
        LazyVStack(spacing: 0) {
            ForEach(section.rows) { row in
                if row.id != section.rows.first?.id { Divider() }
                NavigationLink { AlertProductDestination(productId: row.productId, name: row.name) } label: {
                    AlertItemRow(name: row.name, detail: row.detail, figure: row.figure, figureNote: row.figureNote, figureColor: section.tone.color)
                }
                .buttonStyle(.plain)
            }
        }
        .dsCardBackground()
    }
}

struct StalledMoneyView: View {
    @ObservedObject var viewModel: AlertsViewModel
    let reload: @MainActor () async -> Void

    var body: some View {
        AlertListScreen(title: AlertsOverview.List.stalled.title,
                        intro: "Productos con existencia y sin ventas en 90 días o más. Si toda su existencia es de compras de los últimos 90 días, no cuenta todavía. Los que no tienen ninguna venta registrada van aparte.",
                        reload: reload) {
            if let money = viewModel.stalled.value {
                if money.products == 0 {
                    ContentUnavailableView("No hay dinero detenido", systemImage: "checkmark.circle")
                } else {
                    Text("\(money.products.formatted()) \(money.products == 1 ? "producto" : "productos") · \(ReportFormat.currency("\(money.cash)")) a costo")
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.ink)
                        .padding(.top, DS.Space.s5)
                    ForEach(money.groups) { StalledGroupSection(viewModel: viewModel, group: $0) }
                }
            } else if viewModel.stalled.hasFailed {
                AlertFailure()
            } else {
                SkeletonCard(rows: 6, hasFigure: true)
                    .padding(.top, DS.Space.s5)
            }
        }
        // Also on the way back from a product: a lot just written off must not still be listed.
        .task { await reload() }
    }
}

private struct StalledGroupSection: View {
    @ObservedObject var viewModel: AlertsViewModel
    let group: StalledMoney.Group
    @State private var isLoading = false
    @State private var failed = false

    var body: some View {
        CardHeader(title: group.title) {
            Text("\(group.products.formatted()) · \(ReportFormat.currency("\(group.cash)"))")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Color.ds.muted)
        }
        .padding(.horizontal, DS.Space.s1 + 1)
        .padding(.top, DS.Space.s6)
        .padding(.bottom, DS.Space.s3)
        LazyVStack(spacing: 0) {
            ForEach(group.items) { item in
                if item.id != group.items.first?.id { Divider() }
                StalledMoneyRow(item: item)
            }
            if group.remaining > 0 {
                Divider()
                Button { Task { await loadMore() } } label: { more }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
            }
        }
        .dsCardBackground()
        if failed {
            StatusLabel("No se pudieron cargar más. Inténtalo otra vez.", tone: .critical)
                .padding(.top, DS.Space.s3)
        }
    }

    /// A tap, not the scroll: hundreds of rows would load before the next group could be reached.
    private var more: some View {
        HStack {
            Text("Ver \(min(group.remaining, StalledMoney.pageSize)) más")
                .font(.subheadline)
                .fontWeight(.semibold)
            Spacer()
            if isLoading {
                ProgressView()
            } else {
                Text("quedan \(group.remaining.formatted())")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.ds.muted)
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
    }

    private func loadMore() async {
        isLoading = true
        failed = !(await viewModel.loadMoreStalled(group))
        isLoading = false
    }
}

struct AlertFailure: View {
    var body: some View {
        ContentUnavailableView("Sin datos", systemImage: "wifi.exclamationmark", description: Text(AlertsOverview.failureText))
    }
}
