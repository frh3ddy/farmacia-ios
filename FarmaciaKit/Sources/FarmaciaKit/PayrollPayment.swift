import Foundation

/// One person's payment inside a payroll row of Gastos.
public struct PayrollPayment: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let amountText: String

    /// By name. `names` is Square's, by team member id; someone who left the team isn't in it, and goes last.
    public static func list(_ records: [ExpenseRecord], names: [String: String]) -> [PayrollPayment] {
        let named = records.map { ($0, name(of: $0, in: names)) }
        return named.sorted { ($0.1 == nil ? 1 : 0, $0.1 ?? "", $0.0.id) < ($1.1 == nil ? 1 : 0, $1.1 ?? "", $1.0.id) }
            .map { record, name in
                PayrollPayment(id: record.id, name: name ?? "Persona sin nombre en Square", detail: detail(record),
                               amountText: ExpenseFormat.money(record.amount))
            }
    }

    public static func name(of record: ExpenseRecord, in names: [String: String]) -> String? {
        record.teamMemberId.flatMap { names[$0] }.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func detail(_ record: ExpenseRecord) -> String {
        guard record.isPaid else { return "Por pagar" }
        return record.date.map { "Pagado el \(StoreDay.today(now: $0).shortText)" } ?? "Pagado"
    }
}

extension ExpenseMonth {
    /// The payroll row an open sheet shows. `loaded` is nil when the month failed to load: that isn't the same as
    /// its last payment being gone, so the row stays as `lastSeen`.
    public static func payrollRow(id: String, loaded: ExpenseMonth?, lastSeen: @autoclosure () -> ExpenseMonth) -> Row? {
        (loaded ?? lastSeen()).rows.first { $0.id == id }
    }
}
