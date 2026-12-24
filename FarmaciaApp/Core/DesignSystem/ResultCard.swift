import SwiftUI
import FarmaciaKit

/// The boards' tinted card over a list, with how the last action went.
struct ResultCard<Actions: View>: View {
    let title: String
    var detail: String?
    let tone: Tone
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
            Image(systemName: tone == .positive ? "checkmark" : tone.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                if let detail { Text(detail).font(.caption).monospacedDigit().foregroundStyle(Color.ds.ink2) }
                actions
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: DS.minTapSize, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .background(tone.color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.card))
        .overlay { RoundedRectangle(cornerRadius: DS.Radius.card).strokeBorder(tone.color.opacity(0.4), lineWidth: 0.5) }
    }
}

extension ResultCard where Actions == EmptyView {
    init(title: String, detail: String? = nil, tone: Tone) {
        self.init(title: title, detail: detail, tone: tone) { EmptyView() }
    }
}
