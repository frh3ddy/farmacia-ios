import SwiftUI
import FarmaciaKit

/// The boards' −/+ inside a list row, with what the number means under it ("enviar", "llegaron").
struct RowStepper: View {
    let value: Int
    let range: ClosedRange<Int>
    let caption: String
    /// The product, for VoiceOver.
    let name: String
    var color = Color.ds.ink
    /// − at 1 takes the row off the list: a trash can says so.
    var removes = false
    let set: (Int) -> Void

    var body: some View {
        HStack(spacing: DS.Space.s1) {
            button(removes && value <= 1 ? "trash" : "minus", to: value - 1)
            VStack(spacing: 0) {
                Text("\(value)")
                    .font(.body.weight(.medium).monospacedDigit())
                    .foregroundStyle(color)
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(Color.ds.muted)
            }
            .frame(minWidth: 40)
            button("plus", to: value + 1)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(caption)")
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            let next = direction == .increment ? value + 1 : value - 1
            if range.contains(next) { set(next) }
        }
    }

    private func button(_ icon: String, to next: Int) -> some View {
        Button { set(next) } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(icon == "trash" ? Tone.critical.color : Color.ds.ink)
                .frame(width: 34, height: 34)
                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.chip))
                .frame(width: DS.minTapSize, height: DS.minTapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Hold to go faster; not where − ends in taking the row off.
        .buttonRepeatBehavior(removes ? .disabled : .enabled)
        .disabled(!range.contains(next))
        .opacity(range.contains(next) ? 1 : 0.35)
    }
}

/// The boards' tinted note inside a row: a dot and a sentence.
struct RowNote: View {
    let text: String
    let tone: Tone

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Circle().fill(tone.color).frame(width: 6, height: 6)
            Text(text)
                .font(.caption)
                .foregroundStyle(Color.ds.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s3)
        .background(tone.color.opacity(0.09), in: .rect(cornerRadius: DS.Radius.chip))
        .accessibilityElement(children: .combine)
    }
}
