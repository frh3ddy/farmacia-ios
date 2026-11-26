import Foundation

// MARK: - Pay toast (S21 step 9, D4)
//
// One toast after paying, built from what the API booked (not from what the sheet
// guessed): "Pagaste Renta: $8,500.00. Ya está en gastos de Oriente · diciembre."

public enum PayToast {
    public static func text(name: String, booked: [ExpenseRecord], storeId: String?, locationNames: [String: String]) -> String {
        guard !booked.isEmpty else { return "Pagaste \(name)." }
        let total = booked.reduce(Decimal(0)) { $0 + $1.amount }
        let head = "Pagaste \(name): \(ExpenseFormat.money(total))."

        let mine = booked.filter { $0.locationId == storeId }
        let others = booked.filter { $0.locationId != storeId && $0.locationId != nil }
        let storeName = storeId.flatMap { locationNames[$0] } ?? "esta sucursal"

        // Payroll that also paid people's hours at another store: say where each part went.
        if !mine.isEmpty, !others.isEmpty {
            let mineTotal = mine.reduce(Decimal(0)) { $0 + $1.amount }
            let otherTotal = others.reduce(Decimal(0)) { $0 + $1.amount }
            let otherNames = Array(Set(others.compactMap(\.locationId))).sorted().map { locationNames[$0] ?? "otra sucursal" }
            return "\(head) \(ExpenseFormat.money(mineTotal)) quedan en gastos de \(storeName) y \(ExpenseFormat.money(otherTotal)) en los de \(list(otherNames))."
        }

        let months = list(monthNames(of: booked))
        if booked.allSatisfy({ $0.locationId == nil }) {
            return "\(head) Ya está en los gastos generales del negocio · \(months)."
        }
        return "\(head) Ya está en gastos de \(storeName) · \(months)."
    }

    /// Each month the expenses cover, in calendar order, once.
    private static func monthNames(of booked: [ExpenseRecord]) -> [String] {
        var months: [MonthYear] = []
        for record in booked {
            guard let days = record.coveredDays else { continue }
            var cursor = MonthYear(year: days.lowerBound.year, month: days.lowerBound.month)
            let last = MonthYear(year: days.upperBound.year, month: days.upperBound.month)
            while !(last < cursor) {
                if !months.contains(cursor) { months.append(cursor) }
                cursor = cursor.adding(months: 1)
            }
        }
        return months.sorted { $0 < $1 }.map { MonthYear.monthNames[$0.month - 1].lowercased() }
    }

    private static func list(_ names: [String]) -> String {
        names.count > 1 ? names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1] : names.first ?? ""
    }
}

extension NetworkError {
    /// 409 "Este pago ya se registró": the retry of a payment that did go through.
    public var isAlreadyRegistered: Bool {
        if case .httpError(let status, _) = self { return status == 409 }
        return false
    }
}
