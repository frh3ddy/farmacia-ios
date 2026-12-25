import Foundation

// MARK: - Pending Bills
//
// GET /inventory/reports/profit-loss, `pendingExpenses`: the range's bills that aren't paid, each with
// its share of the range. Board Resultados, "Falta pagar": listed, never subtracted.

public struct PendingBills: Decodable, Sendable {
    public struct Item: Decodable, Sendable {
        let name: String
        let type: String
        /// yyyy-MM-dd
        let dueDate: String
        let locationId: String?
        /// Nil: a bill that varies without an estimate, or payroll while Square is down.
        let amount: String?
        let amountIsEstimate: Bool
    }

    public struct Row: Equatable, Sendable {
        public let name: String
        public let detail: String
        public let amount: String
        public let hasAmount: Bool
    }

    public let items: [Item]
    /// Square didn't answer.
    public let payrollUnavailable: Bool?

    /// The ones of no store: what the whole-business report has and a store's doesn't.
    public var general: PendingBills {
        PendingBills(items: items.filter { $0.locationId == nil }, payrollUnavailable: payrollUnavailable)
    }

    private func isMissingPayroll(_ item: Item) -> Bool {
        payrollUnavailable == true && item.type == "PAYROLL" && item.amount == nil
    }

    public var unpaid: ResultsReading.Unpaid {
        .init(total: items.reduce(0) { $0 + (StoreMonthResult.decimal($1.amount) ?? 0) },
              unknown: items.filter { $0.amount == nil && !isMissingPayroll($0) }.count,
              isPayrollMissing: items.contains(where: isMissingPayroll))
    }

    public var hasEstimate: Bool { items.contains { $0.amount != nil && $0.amountIsEstimate } }

    public func rows(today: String = LocalDay.string(from: Date())) -> [Row] {
        items.map { item in
            if isMissingPayroll(item) {
                return Row(name: item.name, detail: "Square no respondió: sin monto por ahora", amount: "No disponible", hasAmount: false)
            }
            let due = String(item.dueDate.prefix(10))
            let day = LocalDay.date(from: due).map { DisplayDate.shortDay($0, now: LocalDay.date(from: today) ?? Date()) } ?? due
            let detail = due == today ? "Vence hoy" : due < today ? "Venció el \(day)" : "Vence el \(day)"
            let amount = StoreMonthResult.decimal(item.amount).map { (item.amountIsEstimate ? "~" : "") + ExpenseFormat.money($0) }
            return Row(name: item.name, detail: detail, amount: amount ?? "sin monto", hasAmount: amount != nil)
        }
    }

    /// Nil with nothing unpaid.
    public static func heading(_ groups: [PendingBills], month: ResultsReading.Month) -> String? {
        let all = groups.map(\.unpaid)
        let total = all.reduce(Decimal(0)) { $0 + $1.total }, unknown = all.reduce(0) { $0 + $1.unknown }
        var parts: [String] = []
        if total > 0 { parts.append(ExpenseFormat.money(total)) }
        if unknown > 0 { parts.append(ResultsReading.withoutAmount(unknown)) }
        if all.contains(where: \.isPayrollMissing) { parts.append("la nómina") }
        guard !parts.isEmpty else { return nil }
        let start = month.isOver ? "\(month.name.prefix(1).uppercased())\(month.name.dropFirst()) ya cerró, pero falta pagar "
            : "El mes no ha terminado: falta pagar "
        return start + ResultsReading.list(parts) + "."
    }
}
