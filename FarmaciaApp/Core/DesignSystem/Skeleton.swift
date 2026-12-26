import SwiftUI

// MARK: - Skeleton
//
// What a screen shows while its first load runs: grey blocks where the content goes, so nothing moves when it
// arrives. Only for the first load; a refresh keeps what's on screen.

/// A card of rows shaped like LinkRow.
struct SkeletonCard: View {
    var rows = 3
    var hasFigure = false
    var hasPhoto = false

    var body: some View {
        SkeletonRows(rows: rows, hasFigure: hasFigure, hasPhoto: hasPhoto).dsCardBackground()
    }
}

/// The rows alone, for a card that is already there.
struct SkeletonRows: View {
    var rows = 3
    var hasFigure = false
    /// A product row's photo.
    var hasPhoto = false
    @ScaledMetric(relativeTo: .subheadline) private var photoSize: CGFloat = 44

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { index in
                if index > 0 { CardRule() }
                HStack(spacing: DS.Space.s4) {
                    if hasPhoto { RoundedRectangle(cornerRadius: DS.Radius.m).fill(Color.ds.line2).frame(width: photoSize, height: photoSize) }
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
        .skeleton()
    }
}

extension View {
    /// Greys the content out and reads as one "Cargando" to VoiceOver. Still on purpose: the design system has no idle animation.
    func skeleton() -> some View {
        redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cargando")
    }
}
