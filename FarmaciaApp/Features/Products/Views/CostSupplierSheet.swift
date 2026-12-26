import SwiftUI
import FarmaciaKit

/// Board Proveedores, the detail's "Costos y proveedores": who sells the product, at what cost, and how
/// each cost has moved. The board's "Marcar como preferido" and "Agregar proveedor" need server routes
/// that don't exist yet (tasks/proveedores-board-epic.md).
struct CostSupplierSheet: View {
    let productName: String
    let price: Double?
    let lowMarginPct: Double
    @ObservedObject var viewModel: CostSupplierViewModel
    let reload: @MainActor () async -> Void
    let onDone: () -> Void

    @State private var openRow: String?
    private static let historyLimit = 10

    private var rows: [SupplierPrices.Row] {
        let current = viewModel.suppliers.map { supplier in
            SupplierPrices.Supplier(id: supplier.id, name: supplier.name, cost: supplier.costDouble, isPreferred: supplier.isPreferred,
                                    records: records(viewModel.costHistory.first { $0.supplierId == supplier.id }))
        }
        // A supplier that no longer sells it still has its history.
        let past = viewModel.costHistory.filter { group in !viewModel.suppliers.contains { $0.id == group.supplierId } }.map { group in
            SupplierPrices.Supplier(id: group.supplierId, name: group.supplierName,
                                    cost: (group.currentCost ?? group.costHistory.first)?.costDouble ?? 0,
                                    isPreferred: false, records: records(group))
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
            Text("El costo de cada proveedor es el de su última compra. El costo vigente del producto sigue siendo el de la última compra recibida.")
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
        }
    }

    // MARK: Supplier

    @ViewBuilder private func supplier(_ row: SupplierPrices.Row) -> some View {
        let isOpen = openRow == row.id
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            if row.history.isEmpty {
                summary(row, chevron: nil)
            } else {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { openRow = isOpen ? nil : row.id }
                } label: {
                    summary(row, chevron: isOpen ? "chevron.down" : "chevron.right")
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? "Cierra su historial" : "Abre su historial")
            }
            if isOpen { history(row.history) }
        }
        .padding(DS.Space.s5)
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
