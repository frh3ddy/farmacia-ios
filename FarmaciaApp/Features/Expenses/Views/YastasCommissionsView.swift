import SwiftUI
import FarmaciaKit

/// What Yastás reports it paid per period, typed by hand, and confirming it.
struct YastasCommissionsView: View {
    let model: YastasViewModel
    @State private var sheet: YastasSheet?
    @State private var confirming: String?
    private let network = NetworkMonitor.shared

    var body: some View {
        AlertListScreen(title: "Comisiones", intro: "Lo que Yastás reporta por periodo. Captúralo cuando llegue el reporte: no viene de Square.",
                        reload: model.reload) {
            content.padding(.top, DS.Space.s5)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Registrar", systemImage: "plus") { sheet = .commission(model.storeId) }
                    .disabled(!network.isConnected)
            }
        }
        .overlay(alignment: .bottom) { ToastBanner(text: model.toast, dismiss: model.dismissToast) }
        .animation(.default, value: model.toast)
        .sheet(item: $sheet) { $0.form(model) }
    }

    @ViewBuilder
    private var content: some View {
        switch model.commissions {
        case .loading:
            SkeletonCard(rows: 4, hasFigure: true)
        case .failed:
            RetryCard(message: "No pudimos cargar las comisiones.") { Task { await model.reload() } }
        case .loaded(let list) where list.isEmpty:
            ContentUnavailableView("Sin comisiones registradas", systemImage: "percent", description: Text("Toca + cuando llegue el reporte de Yastás."))
        case .loaded(let list):
            VStack(spacing: 0) {
                ForEach(list) { commission in
                    if commission.id != list.first?.id { CardRule() }
                    row(commission)
                }
            }
            .dsCardBackground()
        }
    }

    private func row(_ commission: YastasCommission) -> some View {
        HStack(spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(commission.amountText).font(.subheadline.monospaced().weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(commission.periodText).font(.caption).foregroundStyle(Color.ds.muted)
                if let notes = commission.notes { Text(notes).font(.caption).foregroundStyle(Color.ds.muted) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if commission.isConfirmed {
                StatusLabel("Confirmada", tone: .positive).font(.caption)
            } else {
                Button("Confirmar") {
                    confirming = commission.id
                    Task {
                        await model.confirm(commission)
                        confirming = nil
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .tint(Color.ds.ink)
                .disabled(confirming != nil || !network.isConnected)
                .accessibilityLabel("Confirmar \(commission.amountText), \(commission.periodText)")
            }
        }
        .padding(DS.Space.s5)
    }
}
