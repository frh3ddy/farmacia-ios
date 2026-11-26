import SwiftUI
import FarmaciaKit

// MARK: - Design System
//
// Three layers (the /design-system skill's model, written in Swift):
//   1. Raw values — the canvas palette (`Palette` in FarmaciaKit, from
//      docs/design/tokens.json) and the numbers below.
//   2. Purpose — `Color.ds`, `DS.Space`/`DS.Radius` (canvas), `Tone.color`.
//      Screens use these. The older `DS.Spacing` and `DS.Radius.s…xl` stay
//      until each screen moves to the canvas (S1–S38).
//   3. Components — `AmountField`, `.formKeyboard(…)`, built from layer 2.
//
// Rules (swiftui-pro design guidance):
//   - Text uses built-in text styles (`.body`, `.subheadline`, `.caption`…), never
//     fixed point sizes, so Dynamic Type works.
//   - Anything tappable is at least `DS.minTapSize` tall.
//   - Meaning picks the color: a rule in FarmaciaKit returns a `Tone`, the view
//     shows `tone.color`. Screens don't choose green/orange/red themselves.
//   - Money is ink (`MoneyText`, tabular digits); green means state, never
//     money. Healthy states are neutral; only problems escalate.
//   - No meaning by color alone: a tone also carries a glyph and words.
//   - Empty states are one 44pt `EmptyRow`, not a tall card.
//   (Full list: docs/inventory-ux-brief.md §7 "Detail screens".)
//
// Screens move onto this as they're touched (pilots: CreateProductView,
// ReceiveInventoryFormView — tasks/design-system-epic.md).

enum DS {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
    }

    enum Radius {
        /// Small badges and tags.
        static let s: CGFloat = 4
        /// Thumbnails and chips.
        static let m: CGFloat = 8
        /// Cards.
        static let l: CGFloat = 12
        /// Large tiles (e.g. the product photo).
        static let xl: CGFloat = 16

        // Canvas radius (tokens.json `radius`).
        /// Row card (cómodo), detail cards, 46 pt bottom-bar buttons.
        static let card: CGFloat = 12
        /// Row card (compacto), detail thumbnail.
        static let cardSm: CGFloat = 10
        /// 44 pt buttons, search field, price inputs, row thumbnail.
        static let ctl: CGFloat = 11
        /// Filter chip.
        static let chip: CGFloat = 8.5
        /// Bottom sheet top corners.
        static let sheet: CGFloat = 22
    }

    /// Canvas spacing (tokens.json `spacing`). Screens on the canvas look use
    /// these; `Spacing` stays for the screens not moved yet.
    enum Space {
        /// Glyph to label inside a badge.
        static let s1: CGFloat = 3
        /// Chip row gap; zone B and D gaps in a row.
        static let s2: CGFloat = 5
        /// Icon gap in search; between detail cards.
        static let s3: CGFloat = 7
        /// Gap above the filter chips.
        static let s4: CGFloat = 9
        /// Thumb-to-text gap in a row; card horizontal padding.
        static let s5: CGFloat = 12
        /// Large separations.
        static let s6: CGFloat = 16
        static let s7: CGFloat = 24
        /// Side gutter on list screens.
        static let gutterList: CGFloat = 16
        /// Side gutter in a detail body.
        static let gutterDetail: CGFloat = 12
        /// Vertical gap between row cards.
        static let rowGap: CGFloat = 7
    }

    /// Elevation is a hairline (tokens.json `shadow.hairline`).
    static let hairline: CGFloat = 0.5

    /// Apple's minimum tap target.
    static let minTapSize: CGFloat = 44
}

extension Tone {
    /// The canvas state color (S0 D3): positive → ok, caution → low,
    /// critical → out, info → sel, neutral → muted. Piedra in light mode,
    /// Noche in dark.
    var color: Color {
        Color(light: Palette.piedra[self], dark: Palette.noche[self])
    }
}

// MARK: - Canvas colors
//
// `Color.ds.<token>`: the canvas palette (docs/design/tokens.json via
// `Palette` in FarmaciaKit), Piedra in light mode and Noche in dark. Views
// use these, never hex values.

extension Color {
    static let ds = DSColors()

    /// A color that follows the phone's light/dark setting.
    init(light: RGBA, dark: RGBA) {
        self.init(UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

struct DSColors: Sendable {
    let paper = token(\.paper)
    let card = token(\.card)
    let ink = token(\.ink)
    let ink2 = token(\.ink2)
    let muted = token(\.muted)
    let faint = token(\.faint)
    let line = token(\.line)
    let line2 = token(\.line2)
    let ok = token(\.ok)
    let low = token(\.low)
    let out = token(\.out)
    let sel = token(\.sel)
    let selInk = token(\.selInk)
    let thumb = token(\.thumb)
    let glass = token(\.glass)
    let alertWash = token(\.alertWash)

    private static func token(_ keyPath: KeyPath<Palette, RGBA> & Sendable) -> Color {
        Color(light: Palette.piedra[keyPath: keyPath], dark: Palette.noche[keyPath: keyPath])
    }
}

private extension UIColor {
    convenience init(_ color: RGBA) {
        self.init(red: color.red / 255, green: color.green / 255, blue: color.blue / 255, alpha: color.alpha)
    }
}

// MARK: - Money Text
//
// Money is ink: primary color, tabular digits, cents set smaller than the
// whole part ("$220.00"). Green and red are for state, never for amounts.

struct MoneyText: View {
    let amount: Double
    var font: Font = .title
    var centsFont: Font = .title3

    var body: some View {
        let parts = ReportFormat.currencyParts(amount)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(parts.symbol).font(centsFont)
            Text(parts.whole).font(font)
            Text(parts.fraction).font(centsFont)
        }
        .fontWeight(.bold)
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReportFormat.currency(amount))
    }
}

// MARK: - Empty Row
//
// An empty state is one 44pt row, not a tall card: "Sin movimientos aún".

struct EmptyRow: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
            .padding(.horizontal)
            .background(Color(.systemGray6), in: .rect(cornerRadius: DS.Radius.xl))
    }
}
