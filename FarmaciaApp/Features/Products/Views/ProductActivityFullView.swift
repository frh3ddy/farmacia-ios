import SwiftUI
import FarmaciaKit

// MARK: - Movimientos (board `Movimientos`): a product's receivings and adjustments at this store

struct ProductActivityFullView: View {
    let product: Product
    @ObservedObject var activity: ProductActivityViewModel
    let storeName: String?
    let canViewCosts: Bool
    let reload: () async -> Void
    /// Owner-only Square retry: the message to show. Nil hides the button.
    var retryReceiving: ((InventoryReceiving) async -> String)? = nil
    var retryAdjustment: ((InventoryAdjustment) async -> String)? = nil
    /// Owner-only Corregir costo: nil on success, else the message to show. Nil hides the button.
    var fixReceivingCost: ((InventoryReceiving, Decimal) async -> String?)? = nil

    @State private var tab = MovementList.Tab.all
    @State private var syncRetryMessage = ""
    @State private var showSyncRetryMessage = false
    @State private var costFixReceiving: InventoryReceiving?

    var body: some View {
        let list = activity.movements
        let months = list.months(tab)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Space.s3) {
                tabs(list)
                if activity.isLoading && months.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(DS.Space.s7)
                } else {
                    if let message = list.message(tab) {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Color.ds.muted)
                            .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
                            .padding(.horizontal, DS.Space.s5)
                            .dsCardBackground()
                    }
                    ForEach(months) { month in
                        SectionHeader(month.title)
                        VStack(spacing: 0) {
                            ForEach(month.items) { movement in
                                if movement.id != month.items.first?.id { CardRule() }
                                row(movement)
                            }
                        }
                        .dsCardBackground()
                    }
                }
            }
            .padding(.horizontal, DS.Space.gutterDetail)
            .padding(.bottom, DS.Space.s7)
        }
        .background(Color.ds.paper)
        .pullToRefresh { await reload() }
        .navigationTitle("Movimientos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text("Movimientos").font(.headline)
                    Text([product.displayName, storeName].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
        }
        .sheet(item: $costFixReceiving) { receiving in
            if let fixReceivingCost {
                FixReceivingCostView(receiving: receiving) { cost in
                    await fixReceivingCost(receiving, cost)
                }
            }
        }
        .alert("Square", isPresented: $showSyncRetryMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(syncRetryMessage)
        }
    }

    private func tabs(_ list: MovementList) -> some View {
        Picker("Tipo de movimiento", selection: $tab) {
            ForEach(MovementList.Tab.allCases) { tab in
                Text([tab.rawValue, activity.isLoading ? nil : list.count(tab).map(String.init)].compactMap { $0 }.joined(separator: " ")).tag(tab)
            }
        }
        .pickerStyle(.segmented)
        .padding(.vertical, DS.Space.s3)
    }

    private func row(_ movement: Movement) -> some View {
        let receiving = movement.kind == .receiving ? activity.receivings.first { $0.id == movement.id } : nil
        let adjustment = receiving == nil ? activity.adjustments.first { $0.id == movement.id } : nil
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(movement.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                    Text(movement.meta())
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                    if let note = receiving?.invoiceNumber.map({ "Factura \($0)" }) ?? adjustment.flatMap({ $0.type.note(reason: $0.reason, notes: $0.notes) }) {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                    }
                }
                Spacer(minLength: 0)
                Text(movement.quantityText)
                    .font(.headline.weight(.medium).monospacedDigit())
                    .foregroundStyle(Color.ds.ink)
            }
            .accessibilityElement(children: .combine)

            if let costLine = movement.costLine(canViewCosts: canViewCosts) {
                HStack(spacing: DS.Space.s3) {
                    Text(costLine)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.ds.ink2)
                    Spacer(minLength: 0)
                    if let receiving, fixReceivingCost != nil {
                        Button { costFixReceiving = receiving } label: {
                            HStack(spacing: DS.Space.s1) {
                                Text("Corregir costo")
                                Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.ds.ink)
                            .fixedSize()
                            .frame(minHeight: DS.minTapSize)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(minHeight: DS.minTapSize)
                .padding(.horizontal, DS.Space.s4)
                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.chip))
            }

            if let receiving {
                SquareSyncStatusLine(synced: receiving.squareSynced, error: receiving.squareSyncError,
                                     onRetry: retryReceiving.map { retry in { await showRetryResult(retry(receiving)) } })
            } else if let adjustment {
                SquareSyncStatusLine(synced: adjustment.squareSynced, error: adjustment.squareSyncError,
                                     onRetry: retryAdjustment.map { retry in { await showRetryResult(retry(adjustment)) } })
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4 + 1)
    }

    private func showRetryResult(_ message: String) {
        syncRetryMessage = message
        showSyncRetryMessage = true
    }
}

// MARK: - Corregir costo (owner): a receiving saved with the wrong unit cost

struct FixReceivingCostView: View {
    let receiving: InventoryReceiving
    /// nil on success, else the message to show (a 409 refusal as the API wrote it).
    let save: (Decimal) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var costText = ""
    @State private var isConfirming = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var newCost: Decimal? { ReceivingCostFix.cost(from: costText) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Recibido", value: receiving.formattedDate)
                    LabeledContent("Cantidad", value: "\(receiving.quantity) uds")
                    if let supplier = receiving.supplier?.name {
                        LabeledContent("Proveedor", value: supplier)
                    }
                    LabeledContent("Costo actual", value: ReportFormat.currency(receiving.unitCost))
                }
                Section {
                    TextField("Costo nuevo por unidad", text: $costText)
                        .keyboardType(.decimalPad)
                    if let newCost, ReceivingCostFix.canSave(newCost: newCost, oldCost: receiving.unitCost) {
                        Text(ReceivingCostFix.comparison(oldCost: receiving.unitCost, newCost: newCost))
                            .font(.headline)
                            .monospacedDigit()
                    }
                } footer: {
                    Text("Recalcula esta recepción, su lote, las ventas y mermas que salieron de ella y, si es la más reciente del proveedor, su costo actual.")
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Corregir costo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Guardar") { isConfirming = true }
                            .disabled(!ReceivingCostFix.canSave(newCost: newCost, oldCost: receiving.unitCost))
                    }
                }
            }
            .confirmationDialog("¿Corregir el costo?", isPresented: $isConfirming, titleVisibility: .visible) {
                Button("Corregir costo") { Task { await submit() } }
            } message: {
                if let newCost {
                    Text("\(ReceivingCostFix.comparison(oldCost: receiving.unitCost, newCost: newCost)) por unidad, \(receiving.quantity) uds")
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }

    private func submit() async {
        guard let newCost else { return }
        isSaving = true
        errorMessage = await save(newCost)
        isSaving = false
        if errorMessage == nil { dismiss() }
    }
}
