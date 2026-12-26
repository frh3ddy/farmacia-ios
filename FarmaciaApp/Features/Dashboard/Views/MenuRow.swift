import SwiftUI
import FarmaciaKit

/// A row of Más or Reportes: symbol, what it opens, and beside it a badge or a figure. With large text the
/// trailing part goes under the title.
struct MenuRow<Trailing: View>: View {
    let title: String
    let detail: String
    let systemImage: String
    @ViewBuilder var trailing: Trailing

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var symbolSize: CGFloat = 32

    var body: some View {
        HStack(spacing: DS.Space.s4) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink2)
                .frame(width: symbolSize, height: symbolSize)
                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
                .accessibilityHidden(true)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2))
                : AnyLayout(HStackLayout(spacing: DS.Space.s4))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            AlertChevron()
        }
        .padding(DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension MenuRow where Trailing == EmptyView {
    init(title: String, detail: String, systemImage: String) {
        self.init(title: title, detail: detail, systemImage: systemImage) { EmptyView() }
    }
}
