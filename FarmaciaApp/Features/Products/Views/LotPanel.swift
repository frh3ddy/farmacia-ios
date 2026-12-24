import FarmaciaKit
import SwiftUI

/// What an open lot shows on the product detail: what came in and went out, and its actions.
struct LotPanel: View {
    let batch: BatchValuation
    let onEditExpiry: () -> Void
    var onCorrectCost: (() -> Void)?
    var onShrinkage: (() -> Void)?
    let onDetail: () -> Void

    @StateObject private var model = BatchDetailViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            if let detail = model.batchDetail {
                Text(LotFlow.text(received: detail.originalQuantity, out: detail.totalConsumed, left: detail.quantity))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                if detail.consumptions.isEmpty {
                    Text("Sin movimientos aún")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                ForEach(detail.consumptions.prefix(3)) { move in
                    LabeledContent {
                        Text("−\(move.quantity)")
                            .monospacedDigit()
                    } label: {
                        Text(move.typeLabel)
                        Text(DisplayDate.shortDay(move.consumedAt))
                    }
                    .font(.subheadline)
                }
            } else if model.errorMessage != nil {
                Button("No se pudieron cargar los movimientos · Reintentar", action: load)
                    .font(.caption)
            } else {
                ProgressView()
                    .controlSize(.small)
            }

            FlowLayout(spacing: DS.Spacing.s) {
                action(batch.expiryDate == nil ? "Agregar caducidad" : "Editar caducidad", onEditExpiry)
                if let onCorrectCost { action("Corregir costo", onCorrectCost) }
                if let onShrinkage { action("Merma", onShrinkage) }
                action("Ver detalle", onDetail)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.m)
        .background(Color.ds.paper, in: .rect(cornerRadius: DS.Radius.card))
        // Reloads when an adjustment or receiving changed the lot's quantity.
        .task(id: batch.quantity) { await model.loadBatchDetail(batchId: batch.batchId) }
    }

    private func load() {
        Task { await model.loadBatchDetail(batchId: batch.batchId) }
    }

    private func action(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ds.ink)
            .padding(.horizontal, DS.Spacing.m)
            .frame(minHeight: DS.minTapSize)
            .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.card))
            .buttonStyle(.plain)
    }
}
