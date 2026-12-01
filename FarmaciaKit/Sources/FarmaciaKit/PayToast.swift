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
        // All at another store (a fixed salary books at its home store): name where it went.
        let elsewhere = Array(Set(others.compactMap(\.locationId))).sorted().map { locationNames[$0] ?? "otra sucursal" }
        return "\(head) Ya está en gastos de \(mine.isEmpty && !elsewhere.isEmpty ? list(elsewhere) : storeName) · \(months)."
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

/// POST /expenses/upcoming/:id/pay replays an identical request with 200 and the rows it booked,
/// so no error there means paid: every 409 is a real conflict (paid by someone else, a person
/// already paid here or at another store, or the clientRequestId reused for another payment).
public enum PayError {
    /// The reused clientRequestId 409: the earlier payment stands. Its server text is English.
    public static let reusedRequest = "Ya se registró un pago con otros datos (monto o periodo). Revísalo en Gastos antes de volver a pagar."

    public static func text(_ error: Error, bookedSome: Bool) -> String {
        let network = error as? NetworkError
        var text = network.flatMap(reused) ?? network?.errorDescription.flatMap { $0.isEmpty ? nil : $0 } ?? "No pudimos registrar el pago."
        if bookedSome { text += (text.hasSuffix(".") ? "" : ".") + " Una parte ya quedó registrada: al reintentar no se repite." }
        return text
    }

    /// Switches on the API's stable code, never the message.
    static func reused(_ error: NetworkError) -> String? {
        if case .refused(let refusal) = error, refusal.code == "CLIENT_REQUEST_ID_REUSED" { return reusedRequest }
        return nil
    }
}

extension NetworkError {
    /// Any 409: POST /expenses and the pay route replay an identical request with 200, so this is a conflict, never "saved".
    public var isConflict: Bool {
        if case .httpError(let status, _) = self { return status == 409 }
        return false
    }
}
