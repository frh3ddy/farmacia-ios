import SwiftUI
import FarmaciaKit

struct AlertChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(Color.ds.faint)
            .accessibilityHidden(true)
    }
}

/// A list on Alertas' root: dot, title, what's in it, and how many.
struct AlertOverviewRow: View {
    let title: String
    let detail: String
    /// Nil when it couldn't load: no number and nothing to open.
    let figure: String?
    let dot: Color
    let figureColor: Color

    var body: some View {
        HStack(spacing: DS.Space.s5) {
            Circle()
                .fill(dot)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                Text(detail)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: 0)
            if let figure {
                Text(figure)
                    .font(.title3)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(figureColor)
                AlertChevron()
            }
        }
        .padding(DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A product in one of Alertas' lists: name and why it's there, with a figure on the right.
struct AlertItemRow: View {
    let name: String
    var tag: String?
    var tagTone: Tone = .neutral
    var detail: String?
    var note: String?
    var figure: String?
    var figureNote: String?
    var figureColor: Color = Color.ds.ink

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.s5) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                if let tag { ToneBadge(tag, tone: tagTone) }
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.muted)
                }
                if let note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.ink2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                if let figure {
                    Text(figure)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .foregroundStyle(figureColor)
                }
                if let figureNote {
                    Text(figureNote)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
            }
            .fixedSize()
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Opens its product, except a category, which has none.
struct StalledMoneyRow: View {
    let item: StalledMoney.Item

    var body: some View {
        if let id = item.productId {
            NavigationLink { AlertProductDestination(productId: id, name: item.name) } label: { row }
                .buttonStyle(.plain)
        } else {
            row
        }
    }

    private var row: some View {
        AlertItemRow(name: item.name, tag: item.tag, tagTone: item.tone, detail: item.detail, note: item.action,
                     figure: item.cash.map { ReportFormat.currency($0) }, figureNote: item.cash == nil ? nil : "a costo")
    }
}
