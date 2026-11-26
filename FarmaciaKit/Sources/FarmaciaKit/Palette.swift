import Foundation

// MARK: - Palette
//
// The canvas colors (docs/design/tokens.json): Piedra in light mode, Noche in
// dark (S0 D1; Nieve isn't used). `PaletteTests` reads tokens.json and fails
// when the canvas changes a value and this file doesn't. The app builds
// `Color.ds.<token>` from these; views never hold hex values.

/// One sRGB color: channels 0–255, alpha 0–1, as tokens.json writes them.
public struct RGBA: Sendable, Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(_ red: Double, _ green: Double, _ blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// `#rrggbb` or `rgba(r, g, b, a)`, as tokens.json writes them.
    public init?(css: String) {
        let text = css.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") {
            let hex = text.dropFirst()
            guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
            self.init(Double(value >> 16 & 0xff), Double(value >> 8 & 0xff), Double(value & 0xff))
        } else if text.hasPrefix("rgba("), text.hasSuffix(")") {
            let parts = text.dropFirst(5).dropLast().split(separator: ",")
                .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 4 else { return nil }
            self.init(parts[0], parts[1], parts[2], alpha: parts[3])
        } else {
            return nil
        }
    }
}

public struct Palette: Sendable, Equatable {
    public let paper, card, ink, ink2, muted, faint, line, line2: RGBA
    public let ok, low, out, sel, selInk, thumb, glass, alertWash: RGBA

    /// The token names, as tokens.json spells them.
    public static let tokenNames = [
        "paper", "card", "ink", "ink2", "muted", "faint", "line", "line2",
        "ok", "low", "out", "sel", "selInk", "thumb", "glass", "alertWash",
    ]

    /// A token by its tokens.json name.
    public subscript(name: String) -> RGBA? {
        switch name {
        case "paper": paper
        case "card": card
        case "ink": ink
        case "ink2": ink2
        case "muted": muted
        case "faint": faint
        case "line": line
        case "line2": line2
        case "ok": ok
        case "low": low
        case "out": out
        case "sel": sel
        case "selInk": selInk
        case "thumb": thumb
        case "glass": glass
        case "alertWash": alertWash
        default: nil
        }
    }

    /// The state color for a tone (S0 D3).
    public subscript(tone: Tone) -> RGBA {
        switch tone {
        case .positive: ok
        case .caution: low
        case .critical: out
        case .info: sel
        case .neutral: muted
        }
    }

    /// Light mode.
    public static let piedra = Palette(
        paper: RGBA(0xef, 0xf0, 0xf2),
        card: RGBA(0xff, 0xff, 0xff),
        ink: RGBA(0x10, 0x11, 0x14),
        ink2: RGBA(0x33, 0x36, 0x3b),
        muted: RGBA(0x6e, 0x71, 0x78),
        faint: RGBA(0x9c, 0x9f, 0xa6),
        line: RGBA(0xdf, 0xe0, 0xe3),
        line2: RGBA(0xec, 0xed, 0xef),
        ok: RGBA(0x1a, 0x7a, 0x52),
        low: RGBA(0x9a, 0x5f, 0x06),
        out: RGBA(0xb0, 0x2a, 0x17),
        sel: RGBA(0x0a, 0x64, 0xd8),
        selInk: RGBA(0xff, 0xff, 0xff),
        thumb: RGBA(0xf1, 0xf2, 0xf4),
        glass: RGBA(239, 240, 242, alpha: 0.78),
        alertWash: RGBA(176, 42, 23, alpha: 0.045)
    )

    /// Dark mode.
    public static let noche = Palette(
        paper: RGBA(0x10, 0x11, 0x13),
        card: RGBA(0x1b, 0x1d, 0x20),
        ink: RGBA(0xf2, 0xf3, 0xf4),
        ink2: RGBA(0xd3, 0xd5, 0xd8),
        muted: RGBA(0x96, 0x99, 0x9f),
        faint: RGBA(0x73, 0x76, 0x7c),
        line: RGBA(0x2c, 0x2f, 0x33),
        line2: RGBA(0x23, 0x26, 0x29),
        ok: RGBA(0x57, 0xc2, 0x97),
        low: RGBA(0xe0, 0xa3, 0x4a),
        out: RGBA(0xef, 0x7a, 0x63),
        sel: RGBA(0xf2, 0xf3, 0xf4),
        selInk: RGBA(0x10, 0x11, 0x13),
        thumb: RGBA(0x26, 0x2a, 0x2e),
        glass: RGBA(16, 17, 19, alpha: 0.76),
        alertWash: RGBA(239, 122, 99, alpha: 0.06)
    )
}

// MARK: - Contrast
//
// WCAG 2 contrast ratio from relative luminance (alpha ignored: tokens checked
// for text are opaque).

public enum Contrast {
    public static func ratio(_ a: RGBA, _ b: RGBA) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ color: RGBA) -> Double {
        func linear(_ channel: Double) -> Double {
            let c = channel / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}
