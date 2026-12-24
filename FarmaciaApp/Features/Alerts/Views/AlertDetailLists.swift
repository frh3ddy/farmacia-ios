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
                .monospacedDigit()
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
        AlertListScreen(title: AlertsOverview.List.expiry.title, intro: "Lotes con caducidad en esta sucursal. Los vencidos no se pueden vender.", reload: reload) {
            if let expiry = viewModel.expiry.value {
                if expiry.productCount == 0 {
                    ContentUnavailableView("Nada vencido ni por vencer", systemImage: "checkmark.circle")
                }
                section("Vencidos", expiry.expired, note: "Regístralos como merma desde el producto.", color: Tone.critical.color)
                section("Por vencer · \(Expiry.warningDays) días", expiry.soon, note: nil, color: Tone.caution.color)
            } else if viewModel.expiry.hasFailed {
                AlertFailure()
            }
        }
        // Also on the way back from a product: a lot just written off must not still be listed.
        .task { await reload() }
    }

    @ViewBuilder
    private func section(_ title: String, _ rows: [ExpiryAlerts.Row], note: String?, color: Color) -> some View {
        if !rows.isEmpty {
            AlertListHeader(title: title, count: rows.count)
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    NavigationLink { AlertProductDestination(productId: row.productId, name: row.name) } label: {
                        AlertItemRow(name: row.name, detail: row.detail, note: note, figure: row.figure, figureNote: row.figureNote, figureColor: color)
                    }
                    .buttonStyle(.plain)
                }
            }
            .dsCardBackground()
        }
    }
}

struct StalledMoneyView: View {
    @ObservedObject var viewModel: AlertsViewModel
    let reload: @MainActor () async -> Void

    var body: some View {
        AlertListScreen(title: AlertsOverview.List.stalled.title,
                        intro: "Productos con existencia que llevan mucho tiempo sin moverse. Primero los de más riesgo, luego los de más dinero.", reload: reload) {
            if let money = viewModel.stalled.value {
                if money.items.isEmpty {
                    ContentUnavailableView("No hay dinero detenido", systemImage: "checkmark.circle")
                } else {
                    AlertListHeader(title: "Acción requerida", count: money.items.count)
                    LazyVStack(spacing: 0) {
                        ForEach(money.items) { item in
                            if item.id != money.items.first?.id { Divider() }
                            StalledMoneyRow(item: item)
                        }
                    }
                    .dsCardBackground()
                }
            } else if viewModel.stalled.hasFailed {
                AlertFailure()
            }
        }
        // Also on the way back from a product: a lot just written off must not still be listed.
        .task { await reload() }
    }
}

struct AlertFailure: View {
    var body: some View {
        ContentUnavailableView("Sin datos", systemImage: "wifi.exclamationmark", description: Text(AlertsOverview.failureText))
    }
}
