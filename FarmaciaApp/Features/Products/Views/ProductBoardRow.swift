import SwiftUI
import FarmaciaKit

// MARK: - Product Board Row
//
// One product as the Productos board draws it: the photo, the name with its tag chips, a code line
// ("‖ 7503003406051 · Oriente 26 uds") or, when a state applies, the state's context line, and the price on the
// right with the cost under it (headline over the price when a state applies). A rail on urgent states.
// Cost shows only when `canViewCosts`. Rules: `ProductRowTags`, `BarcodeTail`, `ProductRowLine` in FarmaciaKit.

struct ProductBoardRow: View {
    let product: Product
    /// Settings → "Filas compactas": the board's 11 / 13 pt scale instead of the system caption / callout.
    @AppStorage("compactProductRows") private var compact = false
    private var small: Font { compact ? .caption2 : .caption }
    private var priceFont: Font { compact ? .footnote : .callout }
    var canViewCosts = false
    /// The state's lines; the rail always comes from them, the headline and context only when `showsStateLines`
    /// (a state is chosen), as on the board's start screen where rows carry just a rail.
    var lines: RowLines? = nil
    var showsStateLines = false

    private var shownLines: RowLines? { showsStateLines ? lines : nil }

    private static let photoSize: CGFloat = 52
    @Environment(\.dynamicTypeSize) private var typeSize

    private var tags: ProductRowTags? { product.rowTags }

    var body: some View {
        // At accessibility sizes the price block goes under the name: side by side it left the name a few letters wide.
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s3))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Space.s5))
        return layout {
            HStack(alignment: .top, spacing: DS.Space.s5) {
                photo
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text(tags?.title ?? product.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        .lineLimit(stacked ? 4 : 2)
                    if let tags { ProductTagChips(tags: tags.tags) }
                    detailLine
                }
                if !stacked { Spacer(minLength: DS.Space.s3) }
            }
            trailing(alignment: stacked ? .leading : .trailing)
        }
        .padding(.vertical, DS.Space.s4)
        .padding(.horizontal, DS.Space.s5)
        .overlay(alignment: .leading) {
            if let rail = lines?.rail {
                Rectangle().fill(rail.color).frame(width: 3)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pieces

    private var photo: some View {
        let size = CGSize(width: Self.photoSize, height: Self.photoSize)
        return Group {
            if product.squareImageUrl != nil {
                CachedProductImage(url: product.squareImageUrl, targetSize: size) { letterTile }
            } else {
                letterTile
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: DS.Radius.cardSm))
        .accessibilityHidden(true)
    }

    /// The board's tile, kept for products without a photo.
    private var letterTile: some View {
        ZStack {
            Rectangle().fill(Color.ds.thumb)
            Text(String((tags?.title ?? product.displayName).prefix(1)).uppercased())
                .font(.headline)
                .foregroundStyle(Color.ds.muted)
        }
    }

    @ViewBuilder
    private var detailLine: some View {
        if let context = shownLines?.context {
            Text(context.text)
                .font(small)
                .foregroundStyle(context.tone == .neutral ? Color.ds.muted : context.tone.color)
        } else {
            codeLine
        }
    }

    private var codeLine: some View {
        let code = product.gtin ?? product.sku
        return HStack(spacing: 4) {
            if let code {
                if product.gtin != nil {
                    Image(systemName: "barcode").font(small).foregroundStyle(Color.ds.muted)
                }
                let parts = BarcodeTail.split(code)
                (Text(parts.head).foregroundStyle(Color.ds.muted)
                 + Text(parts.tail).fontWeight(.bold).foregroundStyle(Color.ds.ink2))
                    .font(small.monospaced())
            }
        }
        .lineLimit(1)
    }

    private func trailing(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: DS.Space.s2) {
            if let lines = shownLines {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    if !lines.headline.pre.isEmpty {
                        Text(lines.headline.pre).font(small)
                    }
                    Text(lines.headline.big)
                        .font(priceFont.monospaced().weight(.semibold))
                    if !lines.headline.unit.isEmpty {
                        Text(lines.headline.unit).font(small).foregroundStyle(Color.ds.muted).fixedSize()
                    }
                }
                .foregroundStyle(lines.headline.tone == .neutral ? Color.ds.ink : lines.headline.tone.color)
                if lines.headline.tone != .neutral || lines.headline.big != lines.price {
                    price(lines.price)
                }
            } else if let price = product.sellingPrice {
                self.price(ReportFormat.currency(price))
            }
            if canViewCosts, let cost = shownLines?.costNote ?? product.averageCost.map({ "costo \(ReportFormat.currency($0))" }) {
                Text(cost).font(small.monospaced()).foregroundStyle(Color.ds.muted)
            }
            if shownLines == nil, let stock = product.tracksInventory == false ? nil : product.totalInventory {
                let level = StockLevel(quantity: stock, alert: product.stockAlert, boxes: product.boxesAvailable)
                let tone = level.tone
                Text(level.boxesText ?? (stock == 1 ? "1 ud" : "\(stock) uds"))
                    .font(small.weight(tone == .neutral ? .regular : .semibold))
                    .foregroundStyle(tone == .neutral ? Color.ds.muted : tone.color)
            }
        }
    }

    private func price(_ text: String) -> some View {
        Text(text)
            .font(priceFont.monospaced().weight(.semibold))
            .foregroundStyle(Color.ds.ink)
    }
}
