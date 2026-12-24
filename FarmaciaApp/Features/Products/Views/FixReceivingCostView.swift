import SwiftUI
import FarmaciaKit

// MARK: - Corregir costo (board `Movimientos`, owner): a receiving saved with the wrong unit cost

/// Two steps: the new cost, then Revisar cambios with what the server says it would change. Without that preview
/// (an older server, no connection) it shows the receiving's own numbers and says the rest in words.
struct FixReceivingCostView: View {
    let receiving: InventoryReceiving
    /// Today's price, for the margin with the new cost.
    let price: Double?
    /// Nil on success, else the message to show.
    let save: (Decimal) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var typedCost: Double?
    @State private var isReviewing = false
    @State private var isSaving = false
    @State private var preview: ReceivingCostFix.Preview?
    @State private var isLoadingPreview = false
    @State private var errorMessage: String?

    private enum Field: Hashable { case cost }
    @FocusState private var focusedField: Field?

    private var newCost: Decimal? { ReceivingCostFix.cost(typed: typedCost) }
    private var change: ReceivingCostFix.Change? {
        newCost.flatMap { ReceivingCostFix.Change(oldCost: receiving.unitCost, newCost: $0, quantity: receiving.quantity) }
    }
    private var units: String { "\(receiving.quantity) \(receiving.quantity == 1 ? "ud" : "uds")" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    if let errorMessage { errorCard("No se guardó el costo", errorMessage) }
                    if isReviewing, let refusal = preview?.refusal {
                        errorCard("No se puede corregir", refusal)
                    } else if isReviewing, let change, let newCost {
                        review(change, newCost: newCost)
                    } else {
                        edit
                    }
                }
                .padding(DS.Space.gutterDetail)
            }
            .background(Color.ds.paper)
            .disabled(isSaving)
            .navigationTitle(isReviewing ? "Revisar cambios" : "Corregir costo")
            .navigationBarTitleDisplayMode(.inline)
            .formKeyboard(focus: $focusedField, order: FocusOrder([.cost]))
            .task { focusedField = .cost }
            .task(id: isReviewing) { await loadPreview() }
            .interactiveDismissDisabled(isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if isReviewing {
                        Button("Atrás") {
                            isReviewing = false
                            errorMessage = nil
                        }
                        .disabled(isSaving)
                    } else {
                        Button("Cancelar") { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if !isReviewing {
                        Button("Revisar") {
                            focusedField = nil
                            isLoadingPreview = true
                            isReviewing = true
                        }
                        .disabled(change == nil)
                    }
                }
            }
        }
    }

    // MARK: - Step 1

    @ViewBuilder
    private var edit: some View {
        VStack(spacing: DS.Spacing.s) {
            row("Recepción", receiving.formattedDate)
            if let supplier = receiving.supplier?.name {
                Divider()
                row("Proveedor", supplier)
            }
            Divider()
            row("Cantidad", units)
        }
        .card()

        HStack(alignment: .top, spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                CapLabel("Costo registrado")
                Text(ReportFormat.currency(receiving.unitCost))
                    .font(.title3.weight(.medium))
                    .monospaced()
                    .foregroundStyle(Color.ds.muted)
                    .frame(minHeight: DS.minTapSize)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                CapLabel("Costo correcto · MXN")
                BoardMoneyField(title: "Costo", value: $typedCost, focus: $focusedField, field: Field.cost)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .card()

        if let change {
            VStack(spacing: DS.Spacing.s) {
                row("Diferencia por unidad", change.differenceText, color: change.isIncrease ? Tone.critical.color : Tone.positive.color)
                Divider()
                row("Valor de la recepción", change.totalText)
                if let margin {
                    Divider()
                    row("Margen con este costo", "\(Int(margin.percent.rounded()))% · \(ReportFormat.currency(margin.perUnit))",
                        color: margin.tone == .caution || margin.tone == .critical ? margin.tone.color : Color.ds.ink)
                }
            }
            .card()

            if let jump = change.jumpText {
                Text("\(Text(jump).bold()) · revisa los decimales")
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DS.Spacing.m)
                    .background(Tone.caution.color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.card))
            }
        }
    }

    private var margin: PriceMargin? {
        guard let price, let typedCost else { return nil }
        return PriceMargin(price: price, cost: typedCost)
    }

    // MARK: - Step 2

    @ViewBuilder
    private func review(_ change: ReceivingCostFix.Change, newCost: Decimal) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            CapLabel("Al corregir")
            Text(ReceivingCostFix.comparison(oldCost: receiving.unitCost, newCost: newCost))
                .font(.title3.weight(.medium))
                .monospaced()
                .foregroundStyle(Color.ds.ink)
            CapLabel("Cambiará")
            Divider()
            impact("Esta recepción", "\(units) · \(receiving.formattedDate)", change.totalText)
            if let preview {
                ForEach(preview.lines) { line in
                    Divider()
                    impact(line.title, line.detail, line.value)
                }
            } else if isLoadingPreview {
                Divider()
                ProgressView().frame(maxWidth: .infinity, minHeight: DS.minTapSize)
            } else {
                Divider()
                Text("También se recalculan las ventas y mermas que ya salieron de esta recepción y, si es la más reciente de \(receiving.supplier?.name ?? "su proveedor"), su costo actual.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
        }
        .card()

        saveButton
    }

    private func impact(_ title: String, _ detail: String, _ value: String) -> some View {
        LabeledContent {
            Text(value)
                .font(.subheadline.monospaced())
                .foregroundStyle(Color.ds.ink)
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
            Text(detail)
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var saveButton: some View {
        Button { Task { await submit() } } label: {
            Group {
                if isSaving {
                    ProgressView().tint(Color.ds.card).accessibilityLabel("Guardando")
                } else {
                    Text("Corregir costo")
                }
            }
            .font(.headline)
            .foregroundStyle(Color.ds.card)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
        }
        .buttonStyle(.plain)
        .disabled(isLoadingPreview)
        .opacity(isLoadingPreview ? 0.35 : 1)
    }

    private func errorCard(_ title: String, _ message: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Tone.critical.color)
            Text(message)
                .font(.caption)
                .foregroundStyle(Color.ds.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.m)
        .background(Tone.critical.color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.card))
        .accessibilityElement(children: .combine)
    }

    private func row(_ title: String, _ value: String, color: Color = Color.ds.ink) -> some View {
        LabeledContent {
            Text(value).monospaced().foregroundStyle(color)
        } label: {
            Text(title).foregroundStyle(Color.ds.muted)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private func loadPreview() async {
        preview = nil
        guard isReviewing, let newCost else { return }
        let request = Task { () -> PreviewResponse in
            try await APIClient.shared.request(endpoint: .receivingCostPreview(receivingId: receiving.id), queryParams: ["unitCost": "\(newCost)"])
        }
        // The button waits for this: on a bad connection, 5 s and then the words.
        let limit = Task {
            try await Task.sleep(for: .seconds(5))
            request.cancel()
        }
        let response = try? await request.value
        limit.cancel()
        guard !Task.isCancelled else { return } // back to editing: this was another cost
        preview = response?.data
        isLoadingPreview = false
    }

    private struct PreviewResponse: Decodable { let data: ReceivingCostFix.Preview }

    private func submit() async {
        guard let newCost else { return }
        isSaving = true
        errorMessage = await save(newCost)
        isSaving = false
        if errorMessage == nil { dismiss() }
    }
}
