import SwiftUI
import FarmaciaKit

// MARK: - Yastás
//
// The web's Yastás screen (farmacia-ops YastasScreen.tsx) in the app's cards; there is no board. Opens from Más.

struct YastasView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = YastasViewModel()
    @State private var sheet: YastasSheet?
    private let network = NetworkMonitor.shared

    var body: some View {
        AlertListScreen(title: "Yastás", intro: "La cuenta de Yastás de esta sucursal.", reload: model.reload) {
            if !network.isConnected {
                Label("Sin conexión. Los movimientos se registran cuando vuelva la señal.", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s4)
            }
            balance.padding(.top, DS.Space.s5)
            if case .loaded(let wallet) = model.balance { actions(wallet) }
            if model.access.seesCommissions {
                NavigationLink { YastasCommissionsView(model: model) } label: {
                    MenuRow(title: "Comisiones", detail: "Lo que Yastás reporta por periodo", systemImage: "percent") {
                        if case .loaded(let list) = model.commissions, let badge = YastasCommission.pendingBadge(list) {
                            ToneBadge(badge.text, tone: badge.tone)
                        }
                    }
                }
                .buttonStyle(.plain)
                .dsCardBackground()
                .padding(.top, DS.Space.s4)
            }
            operations
        }
        .overlay(alignment: .bottom) { ToastBanner(text: model.toast, dismiss: model.dismissToast) }
        .animation(.default, value: model.toast)
        .sheet(item: $sheet) { $0.form(model) }
        .task(id: authManager.currentLocation?.id) {
            model.configure(employee: authManager.currentEmployee, role: authManager.currentEmployee?.role,
                            store: authManager.currentLocation, locations: authManager.availableLocations)
            await model.reload()
        }
    }

    // MARK: Balance

    @ViewBuilder
    private var balance: some View {
        switch model.balance {
        case .loading:
            SkeletonCard(rows: 1, hasFigure: true)
        case .failed:
            RetryCard(message: "No pudimos cargar el saldo.") { Task { await model.reload() } }
        case .missing:
            DSCard {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    Text("Sin saldo inicial").font(.headline).foregroundStyle(Color.ds.ink)
                    Text(model.access.canSetOpening
                        ? "Registra el saldo que muestra hoy el portal de Yastás para esta sucursal. Se hace una sola vez."
                        : "El dueño tiene que registrar el saldo inicial para empezar a usar Yastás aquí.")
                        .font(.footnote).foregroundStyle(Color.ds.muted)
                    if model.access.canSetOpening {
                        inkButton("Registrar saldo inicial") { sheet = .opening(model.storeId) }
                    }
                }
            }
        case .loaded(let wallet):
            DSCard {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text("Saldo").font(.caption).foregroundStyle(Color.ds.muted)
                    Text(wallet.balanceText)
                        .font(.largeTitle.monospaced().weight(.semibold))
                        .foregroundStyle(wallet.warning(canLoad: model.access.canLoad) == nil ? Color.ds.ink : Tone.critical.color)
                        .minimumScaleFactor(0.6).lineLimit(1)
                    if let text = wallet.updatedText() {
                        Text(text).font(.caption).foregroundStyle(Color.ds.muted)
                    }
                    if let warning = wallet.warning(canLoad: model.access.canLoad) {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Tone.critical.color)
                            .padding(.top, DS.Space.s2)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func actions(_ wallet: YastasWallet) -> some View {
        VStack(spacing: DS.Space.s4) {
            inkButton("Registrar retiro") { sheet = .withdrawal(model.storeId) }
            if model.access.canLoad {
                plainButton("Registrar recarga") { sheet = .load(model.storeId) }
            }
            if model.access.canTransfer {
                plainButton("Transferir a otra sucursal") {
                    sheet = .transfer(.init(fromLocationId: model.storeId, balance: wallet.balance, stores: model.otherStores))
                }
            }
        }
        .padding(.top, DS.Space.s4)
    }

    private func plainButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.ds.ink)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                .dsCardBackground()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!network.isConnected)
    }

    private func inkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.ds.card)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.l))
        }
        .buttonStyle(.plain)
        .opacity(network.isConnected ? 1 : 0.35)
        .disabled(!network.isConnected)
    }

    // MARK: Movements

    @ViewBuilder
    private var operations: some View {
        switch model.days {
        case .loading:
            SectionHeader("Movimientos")
            SkeletonCard(rows: 5, hasFigure: true)
        case .failed:
            SectionHeader("Movimientos")
            RetryCard(message: "No pudimos cargar los movimientos.") { Task { await model.reload() } }
        case .loaded(let days):
            if days.isEmpty {
                SectionHeader("Movimientos")
                Text("Sin movimientos todavía. Los cobros llegan solos desde Square.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
            } else {
                Text("Un cobro baja el saldo; un retiro o una recarga lo sube.")
                    .font(.caption).foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s6)
            }
            ForEach(days) { day in
                SectionHeader(day.title)
                VStack(spacing: 0) {
                    ForEach(day.rows) { row in
                        if row.id != day.rows.first?.id { CardRule() }
                        operation(row)
                    }
                }
                .dsCardBackground()
            }
        }
    }

    private func operation(_ row: YastasOperations.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(row.detail).font(.caption).foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: 0)
            Text(row.amountText)
                .font(.subheadline.monospaced().weight(.semibold))
                .foregroundStyle(row.raises ? Tone.positive.color : Color.ds.ink)
        }
        .padding(DS.Space.s5)
        .accessibilityElement(children: .combine)
    }
}
