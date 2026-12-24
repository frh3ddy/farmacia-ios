import Foundation

// MARK: - Unpaid Expenses
//
// GET /expenses/pending: the store's bills of the month that aren't paid, so they aren't in
// "Lo que deja {sucursal}" yet. Inicio says how much it will drop.

public struct UnpaidExpenses: Decodable, Sendable {
    public struct Item: Decodable, Sendable {
        public let name: String
        /// Its share of the month; nil: a bill that varies, without an estimate.
        public let amount: String?
        public let amountIsEstimate: Bool
    }

    public let items: [Item]
    public let payrollUnavailable: Bool

    /// Nil with nothing unpaid. Bills with the same name (each week's payroll) are one.
    public func note(storeName: String, monthName: String) -> String? {
        struct Bill {
            var amount: Decimal?
            var isEstimate: Bool
        }
        var bills: [String: Bill] = [:], isFloor = payrollUnavailable
        for item in items {
            let amount = StoreMonthResult.decimal(item.amount)
            var bill = bills[item.name] ?? Bill(amount: nil, isEstimate: false)
            if let amount { bill.amount = (bill.amount ?? 0) + amount } else { isFloor = true }
            bill.isEstimate = bill.isEstimate || item.amountIsEstimate || amount == nil
            bills[item.name] = bill
        }
        guard !bills.isEmpty else { return nil }

        let sorted = bills.sorted { ($0.value.amount ?? 0, $1.key) > ($1.value.amount ?? 0, $0.key) }
        // By amount, so the ones that matter are named.
        var names = sorted.prefix(3).map { name, bill in
            bill.amount.map { "\(name) \(bill.isEstimate ? "~" : "")\(StoreMonthResult.money($0))" } ?? "\(name) (sin monto)"
        }
        if sorted.count > 3 { names.append("\(sorted.count - 3) más") }
        let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1] : names[0]

        let total = bills.values.reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        let drop = total > 0 ? " unos \(StoreMonthResult.money(total))\(isFloor ? " o más" : "")" : ""
        return "Faltan por pagar gastos de \(monthName): \(list). Lo que deja \(storeName) va a bajar\(drop)."
    }
}
