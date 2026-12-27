import Foundation

// MARK: - Editar gasto
//
// What a saved expense can change: PUT /expenses/:id with only what changed, so the bill it paid stays linked.

public struct ExpenseEditDraft: Identifiable, Sendable {
    public struct Request: Encodable, Sendable {
        var description: String?
        var amount: Decimal?
        var date: String?
        var isPaid: Bool?
        var periodStart: String?
        var periodEnd: String?

        public static let paid = Request(isPaid: true)
    }

    public let id: String
    public var name: String
    public var amountText: String
    public var date: StoreDay {
        // Without a period, it counts in the month of its date.
        didSet { if !hasPeriod && from == oldValue && to == oldValue { from = date; to = date } }
    }
    public var isPaid: Bool {
        didSet {
            guard isPaid, date > today else { return }
            // It was dated the day it's due. Paying it now doesn't change the month it's for.
            let months = (from, to), isSameMonth = (date.year, date.month) == (today.year, today.month)
            date = today
            if !isSameMonth { (from, to) = months }
        }
    }
    public var from: StoreDay
    public var to: StoreDay

    public let canDelete: Bool
    public let deleteMessage: String

    private let original: ExpenseRecord
    private let originalName: String
    private let originalDate: StoreDay
    private let originalPeriod: ClosedRange<StoreDay>
    private let today: StoreDay

    /// Nil for payroll, which is one payment per person and week, and for an expense without a date.
    public init?(_ record: ExpenseRecord, role: StaffRole, today: StoreDay) {
        guard record.type != .payroll, let period = record.coveredDays, let paid = record.date else { return nil }
        id = record.id
        original = record
        originalName = record.description ?? record.type.title
        originalDate = StoreDay.today(now: paid)
        originalPeriod = period
        self.today = today
        name = originalName
        amountText = String(ExpenseFormat.money(record.amount).filter { $0 != "$" })
        date = originalDate
        isPaid = record.isPaid
        from = period.lowerBound
        to = period.upperBound
        canDelete = role == .owner || role == .accountant
        let bill = record.recurringExpenseId == nil ? "" : "Su recibo quedará sin pagar. Si se cobra solo, puede volver a registrarse. "
        deleteMessage = bill + "No se puede deshacer."
    }

    public var wasPaid: Bool { original.isPaid }
    private var hasPeriod: Bool { original.periodStart != nil }
    private var amount: Decimal? { ExpenseDraft.amount(from: amountText) }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var canSave: Bool {
        amount != nil && !trimmedName.isEmpty && from <= to && (!isPaid || date <= today) && hasChanges
    }

    private var hasChanges: Bool {
        let r = request
        return r.description != nil || r.amount != nil || r.date != nil || r.isPaid != nil || r.periodStart != nil
    }

    public var request: Request {
        var r = Request()
        if trimmedName != originalName { r.description = trimmedName }
        if let amount, amount != original.amount { r.amount = amount }
        if date != originalDate { r.date = date.string }
        if isPaid != original.isPaid { r.isPaid = isPaid }
        // Without a period, the server counts it on its date.
        let saved = hasPeriod ? originalPeriod : date...date
        if from != saved.lowerBound || to != saved.upperBound {
            r.periodStart = from.string
            r.periodEnd = to.string
        }
        return r
    }

    public var monthsHint: String {
        guard from <= to else { return "El fin del periodo no puede ser antes del inicio." }
        let shares = ExpenseShare.byMonth(type: original.type, amount: amount ?? original.amount, covering: from...to)
        let months = shares.map { MonthYear.monthNames[$0.month.month - 1].lowercased() }
        guard shares.count > 1 else { return "Cuenta completo en \(months.first ?? "")." }
        let isEven = shares.allSatisfy { $0.amount == shares[0].amount }
        let split = isEven ? "\(ExpenseFormat.money(shares[0].amount)) cada mes" : shares.map { ExpenseFormat.money($0.amount) }.joined(separator: " + ")
        return "Cuenta en \(ResultsReading.list(months)): \(split)."
    }
}
