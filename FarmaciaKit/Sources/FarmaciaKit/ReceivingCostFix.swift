import Foundation

// MARK: - Receiving Cost Fix (Corregir costo)
//
// The owner fixes a receiving saved with the wrong unit cost:
// POST /inventory/receive/:id/cost { unitCost } (OWNER only). The API recosts the
// receiving, its batch and lots, past sales and losses from it, and the supplier's
// current cost if it's that supplier's latest receiving. It refuses (409, a message
// to show as-is) when units already moved on: transferred, opened, sold and returned.
// Not queued offline (`OfflineReplay`): a late replay could land after those moves.

public enum ReceivingCostFix {
    public static let failure = "No se pudo corregir el costo"

    /// Matches the API's @Roles('OWNER').
    public static func canFix(isOwner: Bool) -> Bool {
        isOwner
    }

    /// The exact cost of what the cents field holds.
    public static func cost(typed: Double?) -> Decimal? { typed.map { Decimal(Int(($0 * 100).rounded())) / 100 } }

    /// What a new cost changes on the receiving itself. Nil when it's the same cost.
    public struct Change: Equatable, Sendable {
        public let isIncrease: Bool
        public let differenceText: String
        public let totalText: String
        public let jumpText: String?

        public init?(oldCost: String, newCost: Decimal, quantity: Int) {
            guard let old = Decimal(string: oldCost, locale: posix), newCost != old else { return nil }
            let difference = newCost - old, size = abs(difference), units = Decimal(quantity)
            isIncrease = difference > 0
            differenceText = "\(isIncrease ? "▲" : "▼") \(ReportFormat.currency("\(size)"))"
            totalText = "\(ReportFormat.currency("\(old * units)")) → \(ReportFormat.currency("\(newCost * units)"))"
            if old > 0, size / old > Decimal(string: "0.3", locale: posix)! {
                let percent = Int((NSDecimalNumber(decimal: size / old).doubleValue * 100).rounded())
                jumpText = "Es \(percent)% \(isIncrease ? "más" : "menos") que lo registrado"
            } else {
                jumpText = nil
            }
        }
    }

    /// Guardar: a valid cost that changes the receiving's (`oldCost`: the API's decimal string).
    public static func canSave(newCost: Decimal?, oldCost: String) -> Bool {
        guard let newCost else { return false }
        return newCost != Decimal(string: oldCost, locale: posix)
    }

    /// "$30.00 → $26.71", for the sheet and the confirmation.
    public static func comparison(oldCost: String, newCost: Decimal) -> String {
        "\(ReportFormat.currency(oldCost)) → \(ReportFormat.currency("\(newCost)"))"
    }

    public struct Request: Encodable, Equatable, Sendable {
        public let unitCost: Decimal

        public init(unitCost: Decimal) {
            self.unitCost = unitCost
        }
    }

    private static let posix = Locale(identifier: "en_US_POSIX")
}
