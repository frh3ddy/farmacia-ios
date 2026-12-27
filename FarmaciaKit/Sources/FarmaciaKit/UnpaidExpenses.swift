import Foundation

// MARK: - Unpaid Expenses
//
// GET /expenses/pending: the store's bills of the month that aren't paid, so they aren't in
// "Lo que deja {sucursal}" yet. Inicio says how much it will drop.

public struct UnpaidExpenses: Decodable, Sendable {
    public struct Item: Decodable, Sendable {
        public let name: String
        /// Its share of the month; nil: a bill that varies without an estimate, or payroll while Square is down.
        public let amount: String?
        public let amountIsEstimate: Bool
        let dueDate: StoreDay?
    }

    public let items: [Item]

    /// Nil with nothing unpaid. A bill due after this month isn't missing: it's said apart, with its date.
    public func note(storeName: String, monthName: String, today: StoreDay = .today()) -> String? {
        let monthEnd = MonthYear(year: today.year, month: today.month).days.upperBound
        let isLater = { (item: Item) in item.dueDate.map { $0 > monthEnd } ?? false }
        let notes = [Self.missing(items.filter { !isLater($0) }, storeName, monthName), Self.later(items.filter(isLater), storeName, monthName)]
        let text = notes.compactMap { $0 }.joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    private static func later(_ items: [Item], _ storeName: String, _ monthName: String) -> String? {
        guard let bills = Bills(items), let due = items.compactMap(\.dueDate).min() else { return nil }
        let month = monthName.prefix(1).uppercased() + monthName.dropFirst()
        if bills.names.count == 1, let item = items.first {
            let amount = bills.total > 0 ? "\(bills.isEstimate ? "~" : "")\(StoreMonthResult.money(bills.total)) de \(item.name)" : "una parte de \(bills.list)"
            return "\(month) lleva \(amount), que vence el \(due.shortText). Aún no se resta de lo que deja \(storeName)."
        }
        let total = bills.total > 0 ? "unos \(StoreMonthResult.money(bills.total))\(bills.isFloor ? " o más" : "") de gastos" : "gastos"
        return "\(month) lleva \(total) que vencen después: \(bills.list). Aún no se restan de lo que deja \(storeName)."
    }

    private static func missing(_ items: [Item], _ storeName: String, _ monthName: String) -> String? {
        guard let bills = Bills(items) else { return nil }
        let drop = bills.total > 0 ? " unos \(StoreMonthResult.money(bills.total))\(bills.isFloor ? " o más" : "")" : ""
        return "Faltan por pagar gastos de \(monthName): \(bills.list). Lo que deja \(storeName) va a bajar\(drop)."
    }
}

/// Bills with the same name (each week's payroll) are one. Nil with none.
private struct Bills {
    let names: [String], list: String, total: Decimal, isFloor: Bool, isEstimate: Bool

    init?(_ items: [UnpaidExpenses.Item]) {
        struct Bill {
            var amount: Decimal?
            var isEstimate: Bool
        }
        var bills: [String: Bill] = [:], isFloor = false
        for item in items {
            let amount = StoreMonthResult.decimal(item.amount)
            var bill = bills[item.name] ?? Bill(amount: nil, isEstimate: false)
            if let amount { bill.amount = (bill.amount ?? 0) + amount } else { isFloor = true }
            bill.isEstimate = bill.isEstimate || item.amountIsEstimate || amount == nil
            bills[item.name] = bill
        }
        guard !bills.isEmpty else { return nil }
        isEstimate = bills.values.contains(where: \.isEstimate)

        let sorted = bills.sorted { ($0.value.amount ?? 0, $1.key) > ($1.value.amount ?? 0, $0.key) }
        // By amount, so the ones that matter are named.
        var names = sorted.prefix(3).map { name, bill in
            bill.amount.map { "\(name) \(bill.isEstimate ? "~" : "")\(StoreMonthResult.money($0))" } ?? "\(name) (sin monto)"
        }
        if sorted.count > 3 { names.append("\(sorted.count - 3) más") }
        list = names.count > 1 ? names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1] : names[0]

        total = bills.values.reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        self.names = names
        self.isFloor = isFloor
    }
}
