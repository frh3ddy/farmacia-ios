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
    var onEditPrice: (() -> Void)?
    /// Margin at the lot that leaves next, when its cost differs from `unitCost` (`NextLotMargin`).
    var nextLotMargin: PriceMargin?
    /// `CostRiseWarning`, already worded.
    var costWarning: String?
    /// `StalePrice`, already worded.
    var stalePrice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            economicsBox

            if canViewCosts, !isCostLoading, let unitCost {
                Divider()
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
                    capHeader("Precio · \(product.currency ?? "MXN")", editLabel: "Editar precio", edit: onEditPrice)
                    if let price = product.sellingPrice {
                        MoneyText(amount: price)
                            .fontDesign(.monospaced)
                    } else {
                        Text("No definido")
                            .font(.title3)
                            .foregroundStyle(Color.ds.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if canViewCosts {
                    VStack(alignment: .trailing, spacing: DS.Spacing.xxs) {
                        capHeader("Costo", editLabel: "Cambiar costo en Movimientos", edit: onEditCost, trailing: true)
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
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }

            if let price = product.sellingPrice, let cost, let margin = PriceMargin(price: price, cost: cost) {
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
                if let stalePrice { stalePriceLine(stalePrice) }
            }
        }
    }

    /// Quieter than the cost warning, as the board has it: gray, with Revisar for who may edit the price.
    private func stalePriceLine(_ text: String) -> some View {
        HStack(spacing: DS.Spacing.s) {
            Text(text)
                .foregroundStyle(Color.ds.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onEditPrice {
                Button("Revisar", action: onEditPrice)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                    .buttonStyle(.plain)
                    .frame(minHeight: DS.minTapSize)
                    .contentShape(.rect)
                    .accessibilityLabel("Revisar precio")
            }
        }
        .font(.caption)
        .padding(.horizontal, DS.Spacing.s)
        .padding(.vertical, onEditPrice == nil ? DS.Spacing.s : 0)
        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
    }

    /// "Margen 55.5% · $122.00 por unidad", currency stated once. One Text, so it wraps.
    private func capHeader(_ title: String, editLabel: String, edit: (() -> Void)?, trailing: Bool = false) -> some View {
        HStack(spacing: trailing ? DS.Spacing.xs : 0) {
            CapLabel(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let edit {
                Button(action: edit) {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize, alignment: trailing ? .trailing : .center)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(editLabel)
            }
        }
        .frame(height: DS.Spacing.l)
    }

    private func marginLine(_ margin: PriceMargin) -> some View {
        let glyph = margin.tone == .positive
            ? Text("")
            : Text("\(Image(systemName: "exclamationmark.triangle.fill")) ").foregroundStyle(margin.tone.color)
        let percent = Text(String(format: "%.1f%%", margin.percent))
            .foregroundStyle(margin.tone == .positive ? Color.ds.ink : margin.tone.color)
        return HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            CapLabel("Margen")
            Text("\(glyph)\(percent) · \(ReportFormat.currency(margin.perUnit)) por unidad")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func provenanceRow(_ unitCost: UnitCost) -> some View {
        Button {
            onShowSuppliers()
        } label: {
            HStack(spacing: DS.Spacing.s) {
                switch unitCost.source {
                case .supplier(let name, _):
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        HStack(spacing: DS.Spacing.xs) {
                            Text(name)
                                .fontWeight(.medium)
                            if unitCost.isBestPrice {
                                ToneBadge("Mejor precio", tone: .positive)
                            }
                        }
                        let detail = [
                                                        unitCost.showsAllSuppliers ? "\(supplierCount) proveedores" : nil,
                            "ver precios",
                        ].compactMap { $0 }
                        Text(detail.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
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
