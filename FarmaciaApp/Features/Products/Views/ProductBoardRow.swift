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
    let storeName: String
    var canViewCosts = false
    /// The state's lines; the rail always comes from them, the headline and context only when `showsStateLines`
    /// (a state is chosen), as on the board's start screen where rows carry just a rail.
    var lines: RowLines? = nil
    var showsStateLines = false

    private var shownLines: RowLines? { showsStateLines ? lines : nil }

    private static let photoSize: CGFloat = 52
    @Environment(\.dynamicTypeSize) private var typeSize

    private var tags: ProductRowTags? {
        ProductRowTags.make(.init(
            baseName: product.baseName,
            strength: product.medicationDefinition?.strength,
            form: product.medicationDefinition?.form,
            size: product.size,
            isSterile: product.isSterile,
            pieces: product.pieces,
            presentation: product.presentation,
            laboratory: product.laboratory?.name))
    }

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
                        .font(.headline.weight(.medium))
                        .foregroundStyle(Color.ds.ink)
                        .lineLimit(stacked ? 4 : 2)
                    if let tags { tagChips(tags.tags) }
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

    private func tagChips(_ tags: [String]) -> some View {
        FlowLayout(spacing: DS.Space.s1) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .overlay {
                        RoundedRectangle(cornerRadius: 5).strokeBorder(Color.ds.line, lineWidth: DS.hairline)
                    }
            }
        }
    }

    @ViewBuilder
    private var detailLine: some View {
        if let context = shownLines?.context {
            Text(context.text)
                .font(.caption)
                .foregroundStyle(context.tone == .neutral ? Color.ds.muted : context.tone.color)
        } else {
            codeLine
        }
    }

    private var codeLine: some View {
        let code = product.gtin ?? product.sku
        let stock = product.tracksInventory == false ? nil : product.totalInventory
        let tone = stock.map { StockLevel(quantity: $0, alert: product.stockAlert).tone } ?? .neutral
        return HStack(spacing: 4) {
            if let code {
                if product.gtin != nil {
                    Image(systemName: "barcode").font(.caption).foregroundStyle(Color.ds.muted)
                }
                let parts = BarcodeTail.split(code)
                (Text(parts.head).foregroundStyle(Color.ds.muted)
                 + Text(parts.tail).fontWeight(.bold).foregroundStyle(Color.ds.ink2))
                    .font(.caption.monospacedDigit())
            }
            if let stock {
                Text("\(code == nil ? "" : "· ")\(storeName) \(stock == 1 ? "1 ud" : "\(stock) uds")")
                    .font(.caption.weight(tone == .neutral ? .regular : .semibold))
                    .foregroundStyle(tone == .neutral ? Color.ds.muted : tone.color)
            }
        }
        .lineLimit(1)
    }

    private func trailing(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: DS.Space.s2) {
            if let lines = shownLines {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(lines.headline.big)
                        .font(.title3.monospacedDigit().weight(.medium))
                    if !lines.headline.unit.isEmpty {
                        Text(lines.headline.unit).font(.caption).foregroundStyle(Color.ds.muted).fixedSize()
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
                Text(cost).font(.caption.monospacedDigit()).foregroundStyle(Color.ds.muted)
            }
        }
    }

    private func price(_ text: String) -> some View {
        Text(text)
            .font(.body.monospacedDigit().weight(.semibold))
            .foregroundStyle(Color.ds.ink)
    }
}
