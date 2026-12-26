import SwiftUI
import FarmaciaKit

/// Board Proveedores, the detail's "Costos y proveedores": who sells the product, at what cost, and how
/// each cost has moved. The preferred one can be marked by hand, and a price added without receiving.
struct CostSupplierSheet: View {
    let productId: String
    let productName: String
    let price: Double?
    let lowMarginPct: Double
    @ObservedObject var viewModel: CostSupplierViewModel
    /// Owner and manager; the accountant only reads.
    let canEdit: Bool
    @Binding var allSuppliers: [Supplier]
    let loadAllSuppliers: @MainActor () async -> Void
    let reload: @MainActor () async -> Void
    let onDone: () -> Void

    @State private var openRow: String?
    @State private var isMarking = false
    @State private var markError: (supplierId: String, text: String)?
    @State private var showsQuote = false
    private static let historyLimit = 10

    private var rows: [SupplierPrices.Row] {
        let current = viewModel.suppliers.map { supplier in
            SupplierPrices.Supplier(id: supplier.id, name: supplier.name, cost: supplier.costDouble, isPreferred: supplier.isPreferred,
                                    isByHand: supplier.preferredByHand,
                                    records: records(viewModel.costHistory.first { $0.supplierId == supplier.id }))
        }
        // A supplier that no longer sells it still has its history.
        let past = viewModel.costHistory.filter { group in !viewModel.suppliers.contains { $0.id == group.supplierId } }.map { group in
            SupplierPrices.Supplier(id: group.supplierId, name: group.supplierName,
                                    cost: (group.currentCost ?? group.costHistory.first)?.costDouble ?? 0,
                                    isPreferred: false, isListed: false, records: records(group))
        }
        return SupplierPrices.rows(current + past, price: price, lowMarginPct: lowMarginPct)
    }

    private func records(_ group: SupplierCostHistoryGroup?) -> [SupplierPrices.Record] {
        (group?.costHistory ?? []).map {
            .init(id: $0.id, cost: $0.costDouble, date: $0.effectiveAt, source: $0.source, isCurrent: $0.isCurrent)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text([productName, price.map { "precio \(ReportFormat.currency($0))" }].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DS.Space.s6)
                .padding(.bottom, DS.Space.s7)
            }
            .background(Color.ds.paper)
            .navigationTitle("Costos y proveedores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo", action: onDone)
                }
            }
            .navigationDestination(isPresented: $showsQuote) {
                SupplierQuoteView(suppliers: $allSuppliers,
                                  listed: Dictionary(viewModel.suppliers.map { ($0.id, $0.costDouble) }, uniquingKeysWith: { first, _ in first }),
                                  loadSuppliers: loadAllSuppliers) {
                    try await viewModel.quote(supplierId: $0, cost: $1, productId: productId)
                    Task { await reload() } // its history
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        let rows = rows
        if !rows.isEmpty {
            if viewModel.hasFailed {
                HStack {
                    StatusLabel("No se cargó todo: pueden faltar datos.", tone: .caution)
                    Spacer(minLength: DS.Space.s3)
                    Button("Reintentar") { Task { await reload() } }
                        .frame(minHeight: DS.minTapSize)
                }
                .font(.caption)
                .padding(.top, DS.Space.s4)
            }
            CardHeader(title: "Proveedores · del más barato") { CapLabel("Costo · margen").fixedSize() }
                .padding(.top, DS.Space.s6)
                .padding(.bottom, DS.Space.s3)
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { CardRule() }
                    supplier(row)
                }
            }
            .dsCardBackground()
            addButton
            Text("El costo de cada proveedor es el de su última compra, o el que se capturó después. El costo vigente del producto sigue siendo el de la última compra recibida.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .padding(.top, DS.Space.s5)
        } else if viewModel.isLoading {
            ProgressView("Cargando proveedores")
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Space.s7)
        } else if viewModel.hasFailed {
            ContentUnavailableView {
                Label("No se pudieron cargar los proveedores", systemImage: "wifi.exclamationmark")
            } actions: {
                Button("Reintentar") { Task { await reload() } }
            }
        } else {
            ContentUnavailableView("Sin proveedores", systemImage: "building.2",
                                   description: Text("Aparecen al recibir el producto de un proveedor."))
            addButton
        }
    }

    @ViewBuilder private var addButton: some View {
        if canEdit {
            Button("Agregar proveedor", systemImage: "plus") { showsQuote = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                .dsCardBackground()
                .contentShape(.rect)
                .buttonStyle(.plain)
                .padding(.top, DS.Space.s3)
        }
    }

    // MARK: Supplier

    @ViewBuilder private func supplier(_ row: SupplierPrices.Row) -> some View {
        let isOpen = openRow == row.id
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            if row.history.isEmpty && (!canEdit || row.action == nil) {
                summary(row, chevron: nil)
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { openRow = isOpen ? nil : row.id }
                    markError = nil
                } label: {
                    summary(row, chevron: isOpen ? "chevron.down" : "chevron.right")
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? "Cierra el detalle" : "Abre su historial y sus opciones")
            }
            if isOpen {
                if !row.history.isEmpty { history(row.history) }
                if canEdit, let action = row.action { mark(row, action) }
            }
        }
        .padding(DS.Space.s5)
    }

    @ViewBuilder private func mark(_ row: SupplierPrices.Row, _ action: SupplierPrices.Action) -> some View {
        if let note = row.markNote { Text(note).font(.caption).foregroundStyle(Color.ds.muted) }
        if let markError, markError.supplierId == row.id { StatusLabel(markError.text, tone: .critical).font(.caption) }
        Button(action.title) {
            guard !isMarking else { return }
            isMarking = true
            Task {
                defer { isMarking = false }
                do {
                    markError = nil
                    try await viewModel.apply(action, supplierId: row.id, productId: productId)
                } catch { markError = (row.id, error.localizedDescription) }
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(Color.ds.ink)
        .frame(minHeight: DS.minTapSize)
        .disabled(isMarking)
    }

    private func summary(_ row: SupplierPrices.Row, chevron: String?) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s3) { title(row) }
                    VStack(alignment: .leading, spacing: 2) { title(row) }
                }
                Text(row.origin)
                    .font(.caption)
                    .foregroundStyle(row.isOld ? Tone.caution.color : Color.ds.muted)
                if let note = SupplierNote.display(viewModel.suppliers.first { $0.id == row.id }?.notes) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: DS.Space.s4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(ReportFormat.currency(row.cost))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                    .fixedSize()
                if !row.comparison.isEmpty {
                    Text(row.comparison)
                        .font(.caption)
                        .foregroundStyle(row.isLowMargin ? Tone.caution.color : Color.ds.muted)
                        .multilineTextAlignment(.trailing)
                }
            }
            .monospacedDigit()
            if let chevron {
                Image(systemName: chevron)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.muted)
                    .frame(width: 14)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func title(_ row: SupplierPrices.Row) -> some View {
        Text(row.name)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(Color.ds.ink)
        if row.isPreferred { ToneBadge("Preferido", tone: .neutral, systemImage: "star.fill") }
    }

    private func history(_ entries: [SupplierPrices.Entry]) -> some View {
        VStack(spacing: 0) {
            ForEach(entries.prefix(Self.historyLimit)) { entry in
                if entry.id != entries.first?.id { CardRule() }
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.date).foregroundStyle(Color.ds.ink2)
                        Text(entry.kind).foregroundStyle(Color.ds.muted)
                    }
                    Spacer(minLength: DS.Space.s3)
                    if let change = entry.change {
                        Text(change).foregroundStyle((entry.isRise ? Tone.critical : Tone.positive).color)
                    }
                    Text(ReportFormat.currency(entry.cost))
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                        .frame(minWidth: 64, alignment: .trailing)
                        .fixedSize()
                }
                .font(.caption)
                .monospacedDigit()
                .padding(.vertical, DS.Space.s4)
                .accessibilityElement(children: .combine)
            }
            if entries.count > Self.historyLimit {
                let more = entries.count - Self.historyLimit
                Text(more == 1 ? "y 1 registro más" : "y \(more) registros más")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, DS.Space.s4)
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
    }
}
