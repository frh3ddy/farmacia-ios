import SwiftUI
import FarmaciaKit

/// Whether a Conteo general's differences go to the profit: asked when it ends, or changed later.
struct StockCountChoiceSheet: View {
    let report: StockCountReport
    /// Reloads the report after a failed save: it may have been saved.
    let reload: @MainActor () async -> Void

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Bool?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var endedText: String?

    init(report: StockCountReport, reload: @escaping @MainActor () async -> Void) {
        self.report = report
        self.reload = reload
        _chosen = State(initialValue: report.choice)
    }

    private var canSave: Bool { StockCountReport.canSave(chosen: chosen, current: report.isOpen ? nil : report.choice) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                Text(report.isOpen ? "¿Terminar conteo general?" : "¿Qué hacer con las diferencias?")
                    .font(.title3.weight(.bold)).foregroundStyle(Color.ds.ink)
                    .accessibilityAddTraits(.isHeader)
                option(false, "Solo corregir existencias", "La utilidad no cambia.")
                if report.count.canAffectProfit {
                    option(true, "Contar en la utilidad", report.profitText())
                    Text("Puedes cambiarlo después.").font(.caption).foregroundStyle(Color.ds.muted)
                } else {
                    RowNote(text: "Este conteo empezó antes del cambio y solo puede corregir existencias.", tone: .neutral)
                }
                if report.isOpen, let uncounted = report.uncounted, !uncounted.isEmpty, let text = report.uncountedText {
                    RowNote(text: "\(text): se quedan con sus existencias de ahora.", tone: .caution)
                }
                if let endedText { RowNote(text: endedText, tone: .caution) }
                if let errorMessage { StatusLabel(errorMessage, tone: .critical).font(.footnote) }
            }
            .padding(DS.Space.s6)
            .padding(.top, DS.Space.s4)
        }
        .background(Color.ds.paper)
        .safeAreaInset(edge: .bottom) {
            PrimaryActionBar(title: report.isOpen ? "Terminar conteo" : "Guardar", doneTitle: "", isSubmitting: isSaving, isDone: false,
                             isReady: canSave, ink: true) { Task { await save() } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
        // Only a failed save reloads the report under this sheet.
        .onChange(of: report) { old, new in
            if old.isOpen, !new.isOpen {
                // The count had ended: this is now the sheet that changes the choice.
                errorMessage = nil
                endedText = new.endedText(chosen: chosen)
            } else if !new.isOpen, new.choice == chosen {
                // The change was saved, though its answer was lost.
                dismiss()
            }
        }
    }

    private func option(_ value: Bool, _ title: String, _ detail: String) -> some View {
        Button { chosen = value } label: {
            HStack(spacing: DS.Space.s4) {
                Image(systemName: chosen == value ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(chosen == value ? Color.accentColor : Color.ds.muted)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Text(detail).font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(DS.Space.s5)
            .contentShape(.rect)
            .dsCardBackground()
        }
        .buttonStyle(.plain)
        .disabled(isSaving)
        .accessibilityAddTraits(chosen == value ? .isSelected : [])
    }

    /// Both writes can be repeated as they are.
    private func save() async {
        guard canSave, !isSaving, let chosen, let locationId = authManager.currentLocation?.id else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        do {
            try await APIClient.shared.requestVoid(
                endpoint: report.isOpen ? .stockCountEnd(id: report.count.id) : .stockCountProfitChoice(id: report.count.id),
                body: StockCountChoiceRequest(locationId: locationId, affectsProfit: chosen))
            dismiss()
        } catch {
            errorMessage = (error as? NetworkError)?.errorDescription ?? "No se pudo completar"
            await reload()
        }
    }
}
