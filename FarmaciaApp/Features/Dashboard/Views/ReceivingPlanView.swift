import SwiftUI
import FarmaciaKit

/// "Quién recibe a los proveedores": one choice for every store. Confirming it unchanged counts too:
/// that's what marks it as reviewed.
struct ReceivingPlanView: View {
    let stores: [StoreReceiving]
    /// Every store's, by id.
    let names: [String: String]
    /// Also after a failed save: part of it may have been saved.
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pick: ReceivingPlan?
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var current: ReceivingPlan? { ReceivingPlan(stores) }
    private var selected: ReceivingPlan? { pick ?? current }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    if names.count > 1 {
                        Text("Vale para todas las sucursales. Cambia Por pedir y Para traspasar en ellas.")
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                    }
                    ForEach(ReceivingPlan.options(storeIds: names.keys.sorted { names[$0]! < names[$1]! }), id: \.self, content: option)
                    if let errorMessage {
                        StatusLabel(errorMessage, tone: .critical)
                            .font(.caption)
                    }
                    Text("Las existencias no se mueven al cambiar esto: solo cambia qué se sugiere pedir y enviar.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                .disabled(isSaving)
                .padding(DS.Space.s6)
            }
            .background(Color.ds.paper)
            .primaryActionBar(PrimaryActionBar(title: selected == current ? "Confirmar" : "Cambiar", doneTitle: "Guardado", isSubmitting: isSaving, isDone: false,
                                               isReady: selected != nil, ink: true) { Task { await save() } })
            .navigationTitle("Quién recibe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.disabled(isSaving) }
            }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func option(_ plan: ReceivingPlan) -> some View {
        let isPicked = plan == selected
        return Button { pick = plan } label: {
            HStack(alignment: .top, spacing: DS.Space.s4) {
                Image(systemName: isPicked ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isPicked ? Color.ds.ink : Color.ds.faint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.title(names: names) + (plan == current ? " · actual" : ""))
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Text(plan.how(names: names))
                        .font(.caption)
                        .foregroundStyle(Color.ds.ink2)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Space.s5)
            .dsCardBackground()
            .overlay {
                if isPicked { RoundedRectangle(cornerRadius: DS.Radius.card).strokeBorder(Color.ds.ink, lineWidth: 1.5) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func save() async {
        guard let selected, !isSaving, let store = stores.first else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let changes = selected.changes(from: stores)
            // One at a time, in this order: the server refuses a store that buys through one that buys through another.
            for change in changes {
                try await APIClient.shared.requestVoid(endpoint: .updateStockAlertSettings, body: change)
            }
            if changes.isEmpty {
                try await APIClient.shared.requestVoid(endpoint: .updateStockAlertSettings, body: Confirmation(locationId: store.locationId))
            }
            onChanged()
            dismiss()
        } catch {
            errorMessage = "No se guardó todo. Revisa quién recibe ahora y vuelve a intentarlo. \(error.localizedDescription)"
            onChanged()
        }
    }

    private struct Confirmation: Encodable {
        let locationId: String
        let receivingReviewed = true
    }
}
