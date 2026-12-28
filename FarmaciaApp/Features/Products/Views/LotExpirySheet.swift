import SwiftUI
import FarmaciaKit

// MARK: - Lot Expiry Sheet
//
// Agregar / Editar caducidad on one lot (PATCH /inventory/lots/:batchId).

struct LotExpirySheet: View {
    let batch: BatchValuation
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var month: MonthYear?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(batch: BatchValuation, onSaved: @escaping () -> Void) {
        self.batch = batch
        self.onSaved = onSaved
        // An expiry is a calendar day stored at UTC (or Mexico City noon): read it in UTC.
        _month = State(initialValue: batch.expiryDate.map { MonthYear(date: $0, timeZone: .gmt) })
    }

    private var request: LotExpiryRequest? {
        LotExpiryRequest.make(picked: month, current: batch.expiryDate)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                Text("\(Units.text(batch.quantity)) · recibido \(DisplayDate.shortDay(batch.receivedAt))")
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
                MonthYearPicker(title: "Caducidad", value: $month, boardStyle: true)
                    .dsCardBackground()
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Tone.critical.color)
                }
                Spacer()
                Button {
                    Task { await save() }
                } label: {
                    Text(isSaving ? "Guardando…" : "Guardar")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.ds.ink)
                // White on the disabled button's pale fill can't be read.
                .foregroundStyle(request == nil || isSaving ? Color.ds.muted : Color.ds.card)
                .controlSize(.large)
                .disabled(request == nil || isSaving)
            }
            .padding()
            .background(Color.ds.paper)
            .navigationTitle(batch.expiryDate == nil ? "Agregar caducidad" : "Editar caducidad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        guard let request else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: .setLotExpiry(batchId: batch.batchId), body: request)
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
