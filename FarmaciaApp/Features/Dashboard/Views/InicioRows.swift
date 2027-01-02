import SwiftUI
import FarmaciaKit

/// A card's main figure and, beside it or below when it doesn't fit, what it means.
struct BigFigure: View {
    let text: String
    let color: Color
    let note: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                figure
                Spacer(minLength: DS.Space.s4)
                noteText.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                figure.minimumScaleFactor(0.6)
                noteText
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var figure: some View {
        Text(text)
            .font(.title)
            .fontWeight(.medium)
            .monospaced()
            .lineLimit(1)
            .foregroundStyle(color)
    }

    private var noteText: some View {
        Text(note ?? "")
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
    }
}

/// A line of "Lo que deja {sucursal}": label, amount and its share of sales.
struct ResultRow: View {
    let row: StoreMonthResult.Row
    /// False when no row of the card has a share (no sales yet): the amounts go to the edge.
    var hasShares = true
    @ScaledMetric(relativeTo: .caption) private var percentWidth: CGFloat = 36

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.label).foregroundStyle(Color.ds.ink2)
                if let detail = row.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
            }
            Spacer(minLength: DS.Space.s4)
            Text(row.amount)
                .fontWeight(.medium)
                .monospaced()
                .foregroundStyle(row.tone == .neutral ? Color.ds.ink : row.tone.color)
            if hasShares {
                Text(row.percent ?? "")
                    .font(.caption)
                    .monospaced()
                    .foregroundStyle(Color.ds.muted)
                    .frame(minWidth: percentWidth, alignment: .trailing)
            }
        }
        .font(.subheadline)
        .padding(DS.Space.s5)
        .accessibilityElement(children: .combine)
    }
}

/// A card row that opens another screen.
struct LinkRow: View {
    let title: String
    var detail: String?
    var figure: String?
    /// False: the same row, but it opens nothing.
    var opens = true

    var body: some View {
        HStack(spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: DS.Space.s4)
            if let figure {
                Text(figure)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    // "3 de 4" reads as words; an amount is in the number font.
                    .fontDesign(figure.contains(" ") ? .default : .monospaced)
                    .monospacedDigit()
                    .foregroundStyle(Color.ds.ink)
            }
            if opens { AlertChevron() }
        }
        .padding(DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
    }
}
