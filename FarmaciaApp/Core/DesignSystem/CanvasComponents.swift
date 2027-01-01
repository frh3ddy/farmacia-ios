import SwiftUI
import FarmaciaKit

extension View {
    /// The square behind a row's icon or initials. It grows with the text, or a large icon spills out.
    func iconBox(_ side: CGFloat) -> some View { modifier(IconBox(side: side)) }
}

private struct IconBox: ViewModifier {
    @ScaledMetric private var side: CGFloat

    init(side: CGFloat) { _side = ScaledMetric(wrappedValue: side, relativeTo: .footnote) }

    func body(content: Content) -> some View { content.frame(width: side, height: side) }
}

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

/// Settings → "Filas compactas": two Dynamic Type steps down (board scale) on the quick sheet and the detail; the user's own size still applies on top.
struct CompactProductText: ViewModifier {
    @AppStorage("compactProductRows") private var compact = false
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        let all = DynamicTypeSize.allCases
        let lowered = all.firstIndex(of: size).map { all[max(0, $0 - 2)] } ?? size
        content.dynamicTypeSize(compact ? lowered : size)
    }
}

extension View {
    func compactProductText() -> some View { modifier(CompactProductText()) }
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
            CapLabel(title)
                // The label first, the rule takes what's left (a long title wrapped beside it).
                .layoutPriority(1)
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

/// The boards' `.cap`: an uppercase 11 px / 600 / 0.06em label in `muted`, over a field or as a section head.
struct CapLabel: View {
    let title: String
    /// Darker while its field has focus (the boards' `.row:focus-within .cap`).
    var isActive = false

    init(_ title: String, isActive: Bool = false) {
        self.title = title
        self.isActive = isActive
    }

    var body: some View {
        Text(title)
            .font(.caption2)
            .fontWeight(.semibold)
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(isActive ? Color.ds.ink2 : Color.ds.muted)
    }
}

/// The boards' `.row`: a cap label over its control, padded 10 / 12 / 6. The label is hidden from VoiceOver:
/// each control carries its own.
struct BoardCell<Content: View>: View {
    let title: String
    /// Its field has focus (or its picker is open): darker label, `boardFocus` tint.
    var isActive = false
    @ViewBuilder let content: Content

    init(_ title: String, isActive: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.isActive = isActive
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CapLabel(title, isActive: isActive)
                .accessibilityHidden(true)
            content
        }
        .padding(.top, 10)
        .padding(.horizontal, DS.Space.s5)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
        .boardFocus(isActive)
    }
}

extension View {
    /// The boards' focus tint (`sel` at 16%): a fresh money field, a focused or open cell.
    func boardFocus(_ isOn: Bool, radius: CGFloat = 0) -> some View {
        background(isOn ? Color.ds.sel.opacity(0.16) : .clear, in: .rect(cornerRadius: radius))
    }
}

/// The boards' 0.5 pt `line2` rule between rows of a card.
struct CardRule: View {
    /// Between two cells side by side (Costo | Precio, Forma | Vía).
    var vertical = false

    var body: some View {
        Rectangle()
            .fill(Color.ds.line2)
            .frame(width: vertical ? DS.hairline : nil, height: vertical ? nil : DS.hairline)
            .accessibilityHidden(true)
    }
}

/// The boards' option chip: a 32 pt pill inside a 44 pt tap target; picked = `ink` fill.
struct BoardChip: View {
    let title: String
    let isOn: Bool
    /// Stretch to share a row evenly (quick counts), instead of hugging the title (box chips).
    var fills = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .padding(.horizontal, 11)
                .frame(maxWidth: fills ? .infinity : nil, minHeight: 32)
                .foregroundStyle(isOn ? Color.ds.card : Color.ds.ink2)
                .background(isOn ? Color.ds.ink : Color.ds.card, in: .rect(cornerRadius: DS.Radius.chip))
                .overlay {
                    RoundedRectangle(cornerRadius: DS.Radius.chip)
                        .strokeBorder(isOn ? .clear : Color.ds.line, lineWidth: DS.hairline)
                }
                .frame(minHeight: DS.minTapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The boards' select: the value (faint when it's the placeholder) and a chevron; opens a menu.
struct BoardMenu<Content: View>: View {
    /// What VoiceOver reads before the value.
    let label: String
    let value: String
    let isPlaceholder: Bool
    /// The boards' filled 44 pt input look (principio unit, presentación unit) instead of a bare field.
    var filled = false
    @ViewBuilder let content: Content

    var body: some View {
        Menu {
            content
        } label: {
            HStack(spacing: DS.Space.s1) {
                Text(value)
                    .foregroundStyle(isPlaceholder ? Color.ds.faint : Color.ds.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(Color.ds.muted)
            }
            .padding(.horizontal, filled ? 10 : 0)
            .frame(minHeight: DS.minTapSize)
            .background(filled ? Color.ds.line2 : .clear, in: .rect(cornerRadius: DS.Radius.m))
            .contentShape(.rect)
        }
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

extension View {
    /// The boards' filled input: 44 pt tall, `line2` fill, radius 8.
    func boardInput() -> some View {
        padding(.horizontal, 10)
            .frame(minHeight: DS.minTapSize)
            .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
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
