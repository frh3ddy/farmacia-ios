import SwiftUI
import FarmaciaKit

// MARK: - Canvas components (S0 step 3)
//
// The boards' building blocks: a card with a hairline instead of a shadow, the
// `.sechead` cap label with its rule, and a 44 pt row. Text uses text styles
// so Dynamic Type works; colors come from `Color.ds`.

/// A card: `card` fill, radius 12, 0.5 pt `line` hairline (no shadow).
struct DSCard<Content: View>: View {
    var padding: CGFloat = DS.Space.s5
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsCardBackground()
    }
}

extension View {
    /// The canvas card look on any content (fill, radius, hairline), for rows
    /// that manage their own padding.
    func dsCardBackground(radius: CGFloat = DS.Radius.card) -> some View {
        background(Color.ds.card, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(Color.ds.line, lineWidth: DS.hairline)
            }
    }
}

/// The boards' `.sechead`: an uppercase cap label in `muted`, then a hairline
/// rule to the edge. 11 px / 600 / 0.06em on the boards: `.caption2` at the
/// default size (the README notes this differs from `ios-cap` in tokens.json).
struct SectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Text(title)
                .font(.caption2)
                .fontWeight(.semibold)
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(Color.ds.muted)
                .accessibilityAddTraits(.isHeader)
            Rectangle()
                .fill(Color.ds.line)
                .frame(height: DS.hairline)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, DS.Space.s1 + 1)
        .padding(.top, DS.Space.s6)
        .padding(.bottom, DS.Space.s3)
    }
}

/// A row inside a card: at least 44 pt tall, title in `ink`, optional subtitle
/// in `muted`, optional trailing content.
struct DSRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: DS.Space.s5) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s3)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
    }
}

extension DSRow where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

// MARK: - Previews

private struct CanvasComponentsPreview: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader("Operación")
                VStack(spacing: 0) {
                    DSRow(title: "Transferencias", subtitle: "Mover existencias entre sucursales")
                    Divider().overlay(Color.ds.line2)
                    DSRow(title: "Sueltos") {
                        Image(systemName: "chevron.right").foregroundStyle(Color.ds.faint)
                    }
                }
                .dsCardBackground()
                SectionHeader("Estado")
                DSCard {
                    HStack {
                        Text("Sincronizado").foregroundStyle(Tone.positive.color)
                        Spacer()
                        Text("Bajo").foregroundStyle(Tone.caution.color)
                        Spacer()
                        Text("Agotado").foregroundStyle(Tone.critical.color)
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
        }
        .background(Color.ds.paper)
    }
}

#Preview("Piedra") {
    CanvasComponentsPreview().preferredColorScheme(.light)
}

#Preview("Noche") {
    CanvasComponentsPreview().preferredColorScheme(.dark)
}
