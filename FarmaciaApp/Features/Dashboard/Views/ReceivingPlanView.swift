import SwiftUI
import FarmaciaKit

/// "Quién recibe a los proveedores": one choice for every store. Confirming it unchanged counts too:
/// that's what marks it as reviewed.
struct ReceivingPlanView: View {
    let stores: [StoreReceiving]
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
                    if stores.count > 1 {
                        Text("Vale para todas las sucursales. Cambia Por pedir y Para traspasar en ellas.")
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                    }
                    ForEach(ReceivingPlan.options(stores), id: \.self, content: option)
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
                    Text(plan.title(stores) + (plan == current ? " · actual" : ""))
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Text(plan.how(stores))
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
        guard let selected, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: .updateReceivingPlan, body: selected)
            onChanged()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            // An answer that got lost may have been saved: show what the stores have now.
            onChanged()
        }
    }
}
