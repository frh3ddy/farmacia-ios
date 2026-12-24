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

    /// GET /inventory/receive/:id/cost-preview: what the correction would change besides the receiving. Writes nothing.
    public struct Preview: Decodable, Equatable, Sendable {
        struct Moved: Decodable, Equatable, Sendable { let units: Int, costDelta: Double }
        struct Supplier: Decodable, Equatable, Sendable { let name: String, oldCost: Double?, newCost: Double?, changes: Bool }
        struct Product: Decodable, Equatable, Sendable { let sellingPrice: Double?, oldCost: Double?, newCost: Double? }
        struct Blocked: Decodable, Equatable, Sendable { let message: String }

        let sales: Moved, adjustments: Moved, supplier: Supplier?, product: Product?, blocked: Blocked?

        /// Why the server would refuse it. Then there's nothing to confirm.
        public var refusal: String? { blocked?.message }
        public var lines: [Line] {
            var lines: [Line] = []
            if sales.units > 0 {
                let units = sales.units == 1 ? "1 ud vendida" : "\(sales.units) uds vendidas"
                lines.append(Line(title: "Ventas ya hechas", detail: "\(units) · la ganancia \(sales.costDelta > 0 ? "baja" : "sube") \(ReportFormat.currency(abs(sales.costDelta)))", value: signed(sales.costDelta)))
            }
            if adjustments.units > 0 {
                lines.append(Line(title: "Mermas y ajustes", detail: adjustments.units == 1 ? "1 ud" : "\(adjustments.units) uds", value: signed(adjustments.costDelta)))
            }
            if let supplier {
                let costs = [supplier.oldCost, supplier.newCost].compactMap { $0.map { ReportFormat.currency($0) } }.joined(separator: " → ")
                lines.append(Line(title: "Costo actual de \(supplier.name)", detail: supplier.changes ? "es su recepción más reciente" : "no cambia · hay una recepción más reciente",
                                  value: supplier.changes ? costs : "—"))
            }
            if let price = product?.sellingPrice, let old = product?.oldCost, let new = product?.newCost, old != new,
               let before = PriceMargin(price: price, cost: old), let after = PriceMargin(price: price, cost: new) {
                lines.append(Line(title: "Margen del producto", detail: "con el precio de \(ReportFormat.currency(price))",
                                  value: "\(Int(before.percent.rounded()))% → \(Int(after.percent.rounded()))%"))
            }
            return lines
        }

        private func signed(_ amount: Double) -> String { "\(amount < 0 ? "−" : "+")\(ReportFormat.currency(abs(amount)))" }
    }

    public struct Line: Identifiable, Equatable, Sendable {
        public let title: String, detail: String, value: String
        public var id: String { title }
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
