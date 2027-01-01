import SwiftUI
import FarmaciaKit

// MARK: - Product Lots Section (FIFO)
// Owners and managers: the lots in the order FIFO sells them, their age and expiry.

struct ProductLotsSection: View {
    let batches: [BatchValuation]
    let isLoading: Bool
    let hasFailed: Bool
    let onSelectBatch: (String) -> Void
    let onEditExpiry: (BatchValuation) -> Void
    /// Owner only (`ReceivingCostFix.canFix`); nil hides it.
    var onCorrectCost: ((BatchValuation) -> Void)?
    /// Merma is taken FIFO, so it's offered only on the lot that leaves next.
    var onShrinkage: ((BatchValuation) -> Void)?

    @State private var showAllBatches = false
    /// The lot the user tapped open; every lot starts collapsed.
    @State private var openedLot: String?

    var body: some View {
        fifoBatchSection
    }

    private var fifoBatchSection: some View {
        let batches = batches
        return TitledCard(title: "Lotes · FIFO") {
            if !batches.isEmpty {
                Text("\(batches.count) lote\(batches.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
        } content: {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                if batches.isEmpty && isLoading {
                    SkeletonRows(rows: 2, hasFigure: true)
                } else if batches.isEmpty {
                    Text(hasFailed ? AlertsOverview.failureText : "Sin lotes de inventario")
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.muted)
                } else {
                    // One chip, neutral unless something needs attention; shelf age in words.
                    if let sentence = AgingSentence.text(lots: batches) {
                        Text(sentence)
                            .font(.subheadline)
                            .foregroundStyle(Color.ds.muted)
                    }

                    let sortedBatches = BatchValuation.fifoOrder(batches)
                    let nextOutId = BatchValuation.nextOut(batches)?.id
                    if case .list(let shown, let hasMore) = ListPreview(count: sortedBatches.count, limit: 3) {
                        let batchesToShow = showAllBatches ? sortedBatches : Array(sortedBatches.prefix(shown))
                        ForEach(batchesToShow) { batch in
                            Divider()
                            let isOpen = openedLot == batch.id
                            Button {
                                openedLot = isOpen ? nil : batch.id
                            } label: {
                                batchRow(batch, isNextOut: batch.id == nextOutId, isOpen: isOpen,
                                             delta: costDelta(of: batch, in: sortedBatches))
                            }
                            .buttonStyle(.plain)

                            if isOpen {
                                LotPanel(
                                    batch: batch,
                                    onEditExpiry: { onEditExpiry(batch) },
                                    onCorrectCost: batch.source == "PURCHASE" ? onCorrectCost.map { action in { action(batch) } } : nil,
                                    onShrinkage: batch.id == nextOutId ? onShrinkage.map { action in { action(batch) } } : nil,
                                    onDetail: { onSelectBatch(batch.batchId) }
                                )
                            }
                        }

                        if hasMore {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    showAllBatches.toggle()
                                }
                            } label: {
                                HStack {
                                    Text(showAllBatches ? "Ver menos" : "Ver todos")
                                    Image(systemName: showAllBatches ? "chevron.up" : "chevron.down")
                                        .font(.caption)
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ds.ink)
                                .frame(minHeight: DS.minTapSize)
                                .contentShape(.rect)
                            }
                        }
                    }
                }
            }
        }
    }

    /// The aging service's buckets as a bar, with text labels so it isn't color alone.
    private func batchRow(_ batch: BatchValuation, isNextOut: Bool, isOpen: Bool,
                          delta: LotCostDelta?) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                Text("\(batch.quantity) \(batch.quantity == 1 ? "ud" : "uds") × \(ReportFormat.currency(batch.unitCost))")
                    .font(.subheadline.weight(.medium))
                    .monospaced()
                if let delta {
                    Text(delta.text)
                        .font(.caption.weight(.medium))
                        .monospaced()
                        .foregroundStyle(delta.tone.color)
                }
                if isNextOut {
                    Text("SALE SIGUIENTE")
                        .font(.caption2.bold())
                        .padding(.horizontal, DS.Spacing.s)
                        .padding(.vertical, DS.Spacing.xxs)
                        .background(Color.ds.paper, in: .rect(cornerRadius: DS.Radius.m))
                }
                Spacer(minLength: DS.Spacing.s)
                Text(ReportFormat.currency(batch.value))
                    .font(.subheadline.weight(.semibold))
                    .monospaced()
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(receivedLine(batch))
                Spacer(minLength: DS.Spacing.s)
                Text("valor del lote")
            }
            .font(.caption)
            .foregroundStyle(Color.ds.muted)

            expiryLine(batch)
        }
        .padding(.vertical, DS.Spacing.xxs)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(isOpen ? "Contraer" : "Mostrar movimientos y acciones")
    }

    /// Against the lot that leaves just before this one.
    private func costDelta(of batch: BatchValuation, in ordered: [BatchValuation]) -> LotCostDelta? {
        guard let index = ordered.firstIndex(where: { $0.id == batch.id }), index > 0 else { return nil }
        return LotCostDelta.between(previous: ordered[index - 1].unitCost, cost: batch.unitCost)
    }

    private func receivedLine(_ batch: BatchValuation) -> String {
        [
            "Recibido \(DisplayDate.shortDay(batch.receivedAt))",
            batch.source == nil ? nil : batch.sourceLabel.lowercased(),
            batch.supplierName,
            batch.batchNumber.map { "lote \($0)" },
            batch.invoiceNumber.map { "factura \($0)" },
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty && $0 != "lote " && $0 != "factura " }
        .joined(separator: " · ")
    }

    @ViewBuilder
    private func expiryLine(_ batch: BatchValuation) -> some View {
        if let expiry = batch.expiryDate {
            let tone = Expiry.tone(daysUntil: Expiry.daysUntil(expiry))
            Text(Expiry.line(expiry))
                .font(.caption.weight(.medium))
                .foregroundStyle(tone == .neutral ? Color.ds.ink : tone.color)
        } else {
            Text("Sin caducidad")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
    }
}
