import SwiftUI
import FarmaciaKit

// MARK: - Product Economics Box
// Price, cost and margin, then where the cost comes from (opens costs and suppliers).
// Values in, a closure out: no view models (ProductDetailView owns the loads and the sheet).

struct ProductEconomicsBox: View {
    let product: Product
    let canViewCosts: Bool
    /// Suppliers still loading: a placeholder instead of the average cost flipping to theirs.
    let isCostLoading: Bool
    /// The one cost this screen shows, and its margin uses (`UnitCost.pick`).
    let unitCost: UnitCost?
    let supplierCount: Int
    let onShowSuppliers: () -> Void
    /// Set for owner / manager (`CostPencil`): the pencil beside Costo, leading to Movimientos.
    var onEditCost: (() -> Void)?
    /// Margin at the lot that leaves next, when its cost differs from `unitCost` (`NextLotMargin`).
    var nextLotMargin: PriceMargin?
    /// `CostRiseWarning`, already worded.
    var costWarning: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            economicsBox

            if canViewCosts, !isCostLoading, let unitCost {
                provenanceRow(unitCost)
            }
        }
        .card()
    }

    private var economicsBox: some View {
        // Cost: never for a cashier, even if a cached row still carries one.
        let cost = canViewCosts && !isCostLoading ? unitCost?.cost : nil
        return VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    CapLabel("Precio de venta")
                        .frame(height: DS.Spacing.l)
                    if let price = product.sellingPrice {
                        MoneyText(amount: price)
                            .fontDesign(.monospaced)
                    } else {
                        Text("No definido")
                            .font(.title3)
                            .foregroundStyle(Color.ds.muted)
                    }
                }

                Spacer()

                if canViewCosts {
                    VStack(alignment: .trailing, spacing: DS.Spacing.xxs) {
                        HStack(spacing: DS.Spacing.xxs) {
                            CapLabel("Costo")
                            if let onEditCost {
                                Button(action: onEditCost) {
                                    Image(systemName: "pencil")
                                        .font(.caption)
                                        .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                                        .contentShape(.rect)
                                }
                                .accessibilityLabel("Cambiar costo en Movimientos")
                            }
                        }
                        // The pencil keeps its 44 pt tap area without pushing "Costo" down.
                        .frame(height: DS.Spacing.l)
                        if isCostLoading {
                            MoneyText(amount: 0)
                                .fontDesign(.monospaced)
                                .redacted(reason: .placeholder)
                                .accessibilityLabel("Cargando costo")
                        } else if let cost {
                            MoneyText(amount: cost)
                                .fontDesign(.monospaced)
                        } else {
                            Text("—")
                                .font(.title3)
                                .foregroundStyle(Color.ds.muted)
                        }
                    }
                }
            }

            if let price = product.sellingPrice, let cost, let margin = PriceMargin(price: price, cost: cost) {
                Divider()
                marginLine(margin)
                if let next = nextLotMargin {
                    Text("Con el lote que sale ahora: \(String(format: "%.1f%%", next.percent)) · \(ReportFormat.currency(next.perUnit)) por unidad")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .monospacedDigit()
                }
                if let costWarning {
                    Label(costWarning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Tone.caution.color)
                }
            }
        }
    }

    /// "Margen 55.5% · $122.00 por unidad", currency stated once. One Text, so it wraps.
    private func marginLine(_ margin: PriceMargin) -> some View {
        let glyph = margin.tone == .positive
            ? Text("")
            : Text("\(Image(systemName: "exclamationmark.triangle.fill")) ").foregroundStyle(margin.tone.color)
        let percent = Text(String(format: "%.1f%%", margin.percent))
            .fontWeight(.semibold)
            .foregroundStyle(margin.tone.color)
        let perUnit = Text(ReportFormat.currency(margin.perUnit))
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
        return HStack(alignment: .firstTextBaseline) {
            Text("Margen \(glyph)\(percent) · \(perUnit) por unidad")
                .font(.subheadline)
                .foregroundStyle(Color.ds.muted)
                .monospacedDigit()
            Spacer(minLength: 0)
            Text(product.currency ?? "MXN")
                .font(.caption2)
                .foregroundStyle(Color.ds.muted)
        }
    }

    /// Where the cost comes from ("Simi · Mejor precio · compra 1 nov"); opens costs and suppliers.
    /// The cost itself is printed once, above.
    private func provenanceRow(_ unitCost: UnitCost) -> some View {
        Button {
            onShowSuppliers()
        } label: {
            HStack(spacing: DS.Spacing.s) {
                switch unitCost.source {
                case .supplier(let name, let lastPurchase):
                    Image(systemName: "building.2")
                        .foregroundStyle(Color.ds.muted)
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        HStack(spacing: DS.Spacing.xs) {
                            Text(name)
                                .fontWeight(.medium)
                            if unitCost.isBestPrice {
                                ToneBadge("Mejor precio", tone: .positive)
                            }
                        }
                        let detail = [
                            lastPurchase.map { "compra \(DisplayDate.shortDay($0))" },
                            unitCost.showsAllSuppliers ? "\(supplierCount) proveedores" : nil,
                        ].compactMap { $0 }
                        if !detail.isEmpty {
                            Text(detail.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(Color.ds.muted)
                        }
                    }
                case .average:
                    Image(systemName: "function")
                        .foregroundStyle(Color.ds.muted)
                    Text("Costo promedio del inventario")
                        .foregroundStyle(Color.ds.muted)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ver costos y proveedores")
    }
}
