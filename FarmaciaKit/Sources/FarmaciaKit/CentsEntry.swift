import Foundation

// MARK: - Cents Entry
//
// Nuevo producto's Costo / Precio (docs/design/boards/NewProduct.dc.html setCents / focusFor / blurFor / showCents):
//   - digits fill from the right as cents ("1" → 0.01, "125" → 1.25), at most 7, leading zeros dropped (only
//     zeros = $0.00, so a gift's cost can still be 0);
//   - focusing a filled field makes it "fresh": the first digit typed then starts a new amount (a 0, or a
//     deletion, empties it). Blur, clear or any keystroke ends fresh.
// The field shows `display` and hands every edit of its text to `type(_:)`.

public struct CentsEntry: Equatable, Sendable {
    /// Up to 7 digits, no leading zero; "0" = $0.00 (a gift's cost); "" = empty.
    public private(set) var digits: String
    public private(set) var isFresh = false

    private static let maxDigits = 7
    private static let maxCents = 9_999_999

    public init(value: Double?) {
        guard let value, value >= 0 else { digits = ""; return }
        // Past the limit, cap: cutting the digits would turn $150,000.00 into $15,000.00.
        digits = String(Int(min((value * 100).rounded(), Double(Self.maxCents))))
    }

    /// "12,345.67"; "" when empty.
    public var display: String {
        guard let cents = Int(digits) else { return "" }
        let whole = (cents / 100).formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
        return whole + "." + (cents % 100 < 10 ? "0" : "") + String(cents % 100)
    }

    /// The amount, exact; nil when empty.
    public var value: Decimal? { Int(digits).map { Decimal($0) / 100 } }

    public mutating func focus() { isFresh = !digits.isEmpty }
    public mutating func blur() { isFresh = false }
    public mutating func clear() { digits = ""; isFresh = false }

    /// The field's text after an edit.
    /// The keyboard bar's "00": the two cents of a whole-peso amount in one tap.
    public mutating func doubleZero() {
        guard !isFresh, !digits.isEmpty, digits != "0", digits.count + 2 <= Self.maxDigits else { return }
        digits += "00"
    }

    public mutating func type(_ text: String) {
        defer { isFresh = false }
        if isFresh {
            // Fresh: only a 1–9 typed at the end starts the new amount; a deletion or a 0 empties.
            let typed = text.count > display.count ? text.last : nil
            digits = typed.map { ("1"..."9").contains($0) ? String($0) : "" } ?? ""
            return
        }
        let typed = text.filter { $0.isASCII && $0.isNumber }
        let kept = String(typed.drop { $0 == "0" }.prefix(Self.maxDigits))
        // Only zeros typed: $0.00, a real amount (a gift's cost), not an empty field.
        digits = kept.isEmpty && !typed.isEmpty ? "0" : kept
    }
}
