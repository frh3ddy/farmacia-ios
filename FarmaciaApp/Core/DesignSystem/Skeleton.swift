import SwiftUI

// MARK: - Skeleton
//
// What a screen shows while its first load runs: grey blocks where the content goes, so nothing moves when it
// arrives. Only for the first load; a refresh keeps what's on screen.

/// A card of rows shaped like LinkRow.
struct SkeletonCard: View {
    var rows = 3
    var hasFigure = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { index in
                if index > 0 { CardRule() }
                HStack(spacing: DS.Space.s4) {
                    VStack(alignment: .leading, spacing: 2) {
                        // Different lengths, so it reads as text and not as a table.
                        Text(String(repeating: "x", count: [18, 13, 22][index % 3])).font(.subheadline).fontWeight(.semibold)
                        Text(String(repeating: "x", count: [28, 34, 24][index % 3])).font(.caption)
                    }
                    .lineLimit(1)
                    Spacer(minLength: DS.Space.s4)
                    if hasFigure { Text("$0,000").font(.subheadline) }
                }
                .padding(DS.Space.s5)
                .frame(minHeight: DS.minTapSize)
            }
        }
        .dsCardBackground()
        .skeleton()
    }
}

extension View {
    /// Greys the content out, pulses it, and reads as one "Cargando" to VoiceOver.
    func skeleton() -> some View { modifier(SkeletonModifier()) }
}

private struct SkeletonModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDim = false

    func body(content: Content) -> some View {
        content
            .redacted(reason: .placeholder)
            .opacity(isDim ? 0.5 : 1)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cargando")
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever()) { isDim = true }
            }
    }
}
