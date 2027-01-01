import SwiftUI
import FarmaciaKit
import os

// MARK: - Batch Detail View
// Tapped from a lot row in ProductDetailView's Lotes FIFO section.
// Shows the lot's receipt (or the adjustment that created it), how much is left,
// and every sale/adjustment that took units from it.

struct BatchDetailView: View {
    let batchId: String
    let productName: String

    @StateObject private var viewModel = BatchDetailViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ScrollView {
                        VStack(spacing: DS.Space.s6) {
                            SkeletonCard(rows: 3, hasFigure: true)
                            SkeletonCard(rows: 4, hasFigure: true)
                        }
                        .padding(DS.Space.gutterList)
                    }
                    .background(Color.ds.paper)
                } else if let detail = viewModel.batchDetail {
                    ScrollView {
                        VStack(alignment: .leading, spacing: DS.Space.s6) {
                            overviewCard(detail)
                            if let receiving = detail.receiving {
                                receivingCard(receiving, expiry: detail.expiryDate)
                            }
                            if let adjustment = detail.adjustment {
                                adjustmentCard(adjustment)
                            }
                            historyCard(detail)
                        }
                        .padding(DS.Space.gutterList)
                    }
                    .background(Color.ds.paper)
                } else if let error = viewModel.errorMessage {
                    ContentUnavailableView {
                        Label("No se pudo cargar el lote", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Reintentar") {
                            Task { await viewModel.loadBatchDetail(batchId: batchId) }
                        }
                        .inkProminent()
                    }
                }
            }
            .navigationTitle("Lote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .task {
            await viewModel.loadBatchDetail(batchId: batchId)
        }
    }

    // MARK: - Overview

    private func overviewCard(_ detail: BatchDetail) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
                Text(productName)
                    .font(.headline)
                    .foregroundStyle(Color.ds.ink)
                Spacer(minLength: 0)
                ToneBadge(detail.sourceLabel, tone: .neutral)
            }
            Text([detail.locationName, detail.productSku.map { "SKU \($0)" }].compactMap { $0 }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Color.ds.muted)

            CardRule()

            HStack(alignment: .top, spacing: DS.Space.s4) {
                figure("Quedan", "\(detail.quantity)", tone: StockLevel(quantity: detail.quantity) == .out ? .critical : .neutral)
                figure("Costo", detail.formattedUnitCost)
                figure("Valor", detail.formattedCurrentValue)
            }

            // An old lot may report original 0; never let the bar's total be 0.
            ProgressView(value: Double(detail.quantity), total: Double(max(detail.originalQuantity, detail.quantity, 1)))
                .tint(Color.ds.ink)
                .accessibilityHidden(true)
            HStack {
                Text(LotFlow.text(received: detail.originalQuantity, out: detail.totalConsumed, left: detail.quantity))
                Spacer(minLength: DS.Space.s4)
                Text("\(detail.ageDays) \(detail.ageDays == 1 ? "día" : "días") aquí")
                    .foregroundStyle(ageTone(detail) == .neutral ? Color.ds.muted : ageTone(detail).color)
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(Color.ds.muted)
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    private func ageTone(_ detail: BatchDetail) -> Tone { BatchAge.tone(days: detail.ageDays) }

    // MARK: - Receipt

    private func receivingCard(_ receiving: BatchReceivingDetail, expiry: Date?) -> some View {
        section("Recepción") {
            if let supplier = receiving.supplierName { infoRow("Proveedor", supplier) }
            if let lot = receiving.batchNumber, !lot.isEmpty { infoRow("Lote", lot, isNumber: true) }
            if let expiry {
                let tone = Expiry.tone(daysUntil: Expiry.daysUntil(expiry))
                infoRow(tone == .critical ? "Vencido" : "Vence", Expiry.month(expiry), tone: tone)
            }
            if let mfg = receiving.manufacturingDate { infoRow("Fabricación", Expiry.display(mfg)) }
            if let invoice = receiving.invoiceNumber, !invoice.isEmpty { infoRow("Factura", invoice, isNumber: true) }
            infoRow("Recibido", receiving.receivedAt.formatted(date: .abbreviated, time: .shortened))
            if let notes = receiving.notes, !notes.isEmpty { infoRow("Notas", notes) }
        }
    }

    // MARK: - Created by Adjustment

    private func adjustmentCard(_ adjustment: BatchAdjustmentDetail) -> some View {
        section("Creado por ajuste") {
            infoRow("Tipo", AdjustmentType.label(adjustment.type))
            if let reason = adjustment.reason, !reason.isEmpty { infoRow("Motivo", reason) }
            if let notes = adjustment.notes, !notes.isEmpty { infoRow("Notas", notes) }
            infoRow("Fecha", adjustment.adjustedAt.formatted(date: .abbreviated, time: .shortened))
        }
    }

    // MARK: - History (newest first)

    @ViewBuilder
    private func historyCard(_ detail: BatchDetail) -> some View {
        let rows = Array(detail.consumptions.reversed())
        section("Movimientos") {
            if rows.isEmpty {
                Text("Ninguna venta ni ajuste ha tomado piezas de este lote.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.vertical, DS.Space.s4)
            }
            ForEach(rows) { move in
                if move.id != rows.first?.id { CardRule() }
                historyRow(move)
            }
        }
    }

    private func historyRow(_ move: BatchConsumption) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(move.typeLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                Text([move.consumedAt.formatted(date: .abbreviated, time: .shortened), move.sale.map { "#\($0.squareId.suffix(6))" }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: DS.Space.s1) {
                Text(StockImpact(before: nil, change: -move.quantity)?.changeText ?? "\(move.quantity)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.ds.ink)
                Text(move.formattedTotalCost)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            .monospaced()
        }
        .padding(.vertical, DS.Space.s4)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Pieces

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            SectionHeader(title)
            VStack(alignment: .leading, spacing: 0) { rows() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DS.Space.s5)
                .padding(.vertical, DS.Space.s2)
                .dsCardBackground()
        }
    }

    private func figure(_ label: String, _ value: String, tone: Tone = .neutral) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            CapLabel(label)
            Text(value)
                .font(.headline.weight(.medium))
                .monospaced()
                .foregroundStyle(tone == .neutral ? Color.ds.ink : tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func infoRow(_ label: String, _ value: String, isNumber: Bool = false, tone: Tone = .neutral) -> some View {
        LabeledContent {
            Text(value)
                .fontWeight(.medium)
                .fontDesign(isNumber ? .monospaced : .default)
                .foregroundStyle(tone == .neutral ? Color.ds.ink : tone.color)
                .multilineTextAlignment(.trailing)
        } label: {
            Text(label).foregroundStyle(Color.ds.muted)
        }
        .font(.subheadline)
        .padding(.vertical, DS.Space.s3)
    }
}

// MARK: - Batch Detail ViewModel

@MainActor
class BatchDetailViewModel: ObservableObject {
    @Published var batchDetail: BatchDetail?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let apiClient = APIClient.shared

    func loadBatchDetail(batchId: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response: BatchDetailResponse = try await apiClient.request(
                endpoint: .batchDetail(batchId: batchId)
            )
            batchDetail = response.data
        } catch {
            Logger.app.error("Failed to load batch detail: \(error)")
            errorMessage = error.localizedDescription
            batchDetail = nil
        }
    }
}

// MARK: - Preview

#Preview {
    BatchDetailView(batchId: "test-batch-1", productName: "Paracetamol 500mg")
}
