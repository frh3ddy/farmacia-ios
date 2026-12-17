import SwiftUI
import FarmaciaKit

// MARK: - Product Row (Enhanced with stock badges and margin)

struct ProductRow: View {
    let product: Product
    var riskLevel: InventoryRiskLevel? = nil
    /// Margin comes from cost: pass `authManager.canViewCosts`. Off unless asked, so a
    /// list that forgets can't show a cashier margins (e.g. from a cached owner row).
    var showsMargin = false
    /// The board's row lines (headline, context, rail) when the row is in a state; nil keeps the plain row.
    var lines: RowLines? = nil
    
    var body: some View {
        if let lines {
            stateRow(lines)
        } else {
            plainRow
        }
    }

    /// Productos board: name and context line on the left, the state's headline over the price on the right,
    /// and a rail on the leading edge for urgent states.
    private func stateRow(_ lines: RowLines) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(product.displayName)
                    .font(.headline)
                    .lineLimit(2)
                if let context = lines.context {
                    Text(context.text)
                        .font(.caption)
                        .foregroundStyle(context.tone == .neutral ? Color.secondary : context.tone.color)
                }
            }
            Spacer(minLength: DS.Spacing.s)
            VStack(alignment: .trailing, spacing: DS.Spacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(lines.headline.big)
                        .font(.title3.monospacedDigit().weight(.medium))
                    if !lines.headline.unit.isEmpty {
                        Text(lines.headline.unit)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .foregroundStyle(lines.headline.tone == .neutral ? Color.primary : lines.headline.tone.color)
                if lines.headline.tone != .neutral || lines.headline.big != lines.price {
                    Text(lines.price)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                }
                if let costNote = lines.costNote {
                    Text(costNote)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, DS.Spacing.xs)
        .overlay(alignment: .leading) {
            if let rail = lines.rail {
                Rectangle().fill(rail.color).frame(width: 3)
                    .padding(.leading, -DS.Spacing.l)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var plainRow: some View {
        HStack(spacing: DS.Spacing.m) {
            // Product Image or Placeholder (cached + downsampled to display size)
            if product.squareImageUrl != nil {
                CachedProductImage(url: product.squareImageUrl, targetSize: CGSize(width: 50, height: 50)) {
                    productPlaceholder
                }
                .frame(width: 50, height: 50)
                .clipShape(.rect(cornerRadius: DS.Radius.m))
            } else {
                productPlaceholder
            }
            
            // Product Info
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(product.displayName)
                    .font(.headline)
                    .lineLimit(1)
                
                HStack(spacing: 6) {
                    if let sku = product.sku {
                        Text(sku)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    if product.hasSquareSync == true {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(Tone.positive.color)
                    }
                    
                    // Stock badge
                    stockBadge
                    
                    // Risk badge (from aging service)
                    if let risk = riskLevel, risk == .high || risk == .critical {
                        ToneBadge(risk == .critical ? "Crítico" : "Riesgo", color: risk.color)
                    }
                }
            }
            
            Spacer()
            
            // Price, Margin, and Stock
            VStack(alignment: .trailing, spacing: DS.Spacing.xs) {
                if let price = product.formattedPrice {
                    Text(price)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                }
                
                // Margin indicator
                if showsMargin, let margin = product.profitMargin {
                    ToneBadge(String(format: "%.0f%%", margin), tone: Margin.tone(forPercent: margin))
                }
                
                if let stock = product.totalInventory {
                    Text("\(stock) uds")
                        .font(.caption)
                        .foregroundStyle(StockLevel(quantity: stock, alert: product.stockAlert) == .out ? Tone.critical.color : .secondary)
                }
            }
        }
        .padding(.vertical, DS.Spacing.xs)
    }
    
    /// Shown with no stock info too (counts as 0), as before.
    @ViewBuilder
    private var stockBadge: some View {
        let quantity = product.totalInventory ?? 0
        let level = StockLevel(quantity: quantity, alert: product.stockAlert)
        if let label = StockLevel.badgeText(quantity: quantity, alert: product.stockAlert) {
            ToneBadge(label, tone: level.tone)
        }
    }
    
    private var productPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.m)
                .fill(.fill.tertiary)
                .frame(width: 50, height: 50)
            
            Image(systemName: "shippingbox")
                .foregroundStyle(.secondary)
        }
    }
}

