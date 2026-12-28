import SwiftUI
import FarmaciaKit

// MARK: - Archivar producto (S38 #21, owner only)
//
// Board: farmacia-design boards/Editar.dc.html, the archive sheet. Confirm first;
// POST /products/:id/archive refuses (409) while any store has stock, and the sheet
// then shows where it is (GET /products/:id/stock) with "Contar existencias". The
// words come from `ArchiveText`.

struct ArchiveProductSheet: View {
    enum Outcome {
        case archived
        /// "Contar existencias": Editar closes and the detail opens the count.
        case count
    }

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss

    let product: Product
    let onOutcome: (Outcome) -> Void

    @State private var isArchiving = false
    @State private var refusal: ArchiveText.StockRefusal?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            if let refusal {
                refused(refusal)
            } else {
                confirm
            }
        }
        .padding()
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.medium])
        .presentationBackground(Color.ds.card)
        .interactiveDismissDisabled(isArchiving)
    }

    private var confirm: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("Archivar producto")
                .font(.headline)
            Text(ArchiveText.confirm(name: product.displayName))
                .font(.subheadline)
            Text("Puedes desarchivarlo en Productos › Archivados.")
                .font(.footnote)
                .foregroundStyle(Color.ds.muted)
            if let failure {
                StatusLabel(failure, tone: .critical)
            }
            HStack(spacing: DS.Spacing.s) {
                Button { dismiss() } label: { Text("Cancelar").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                Button(role: .destructive) {
                    Task { await archive() }
                } label: {
                    if isArchiving {
                        ProgressView().accessibilityLabel("Archivando").frame(maxWidth: .infinity)
                    } else {
                        Text("Archivar").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(Tone.critical.color)
                .foregroundStyle(Color.ds.paper)
            }
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: DS.Radius.card))
            .fontWeight(.semibold)
            .disabled(isArchiving)
            .padding(.top, DS.Spacing.xs)
        }
    }

    private func refused(_ refusal: ArchiveText.StockRefusal) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Label(refusal.title, systemImage: "exclamationmark.circle")
                .font(.headline)
                .foregroundStyle(Tone.critical.color)
            VStack(spacing: 0) {
                ForEach(refusal.rows, id: \.store) { row in
                    LabeledContent(row.store, value: row.units)
                        .padding(.vertical, DS.Spacing.xs)
                    if row != refusal.rows.last { Divider() }
                }
            }
            Text(refusal.hint)
                .font(.footnote)
                .foregroundStyle(Color.ds.muted)
            HStack(spacing: DS.Spacing.s) {
                Button { dismiss() } label: { Text("Cerrar").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                if authManager.canManageInventory {
                    Button {
                        onOutcome(.count)
                        dismiss()
                    } label: {
                        Text("Contar existencias").frame(maxWidth: .infinity)
                    }
                    .inkProminent()
                }
            }
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: DS.Radius.card))
            .fontWeight(.semibold)
            .padding(.top, DS.Spacing.xs)
        }
    }

    private func archive() async {
        guard !isArchiving else { return }
        isArchiving = true
        defer { isArchiving = false }
        failure = nil
        do {
            try await APIClient.shared.requestVoid(endpoint: .archiveProduct(id: product.id))
            onOutcome(.archived)
            dismiss()
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            let stock = await APIClient.shared.storeStock(productId: product.id)
            if let refusal = ArchiveText.stockRefusal(after: error, stock: stock,
                                                      currentLocationId: authManager.currentLocation?.id) {
                self.refusal = refusal
            } else {
                failure = ProductEditDraft.message(for: error)
            }
        }
    }
}
