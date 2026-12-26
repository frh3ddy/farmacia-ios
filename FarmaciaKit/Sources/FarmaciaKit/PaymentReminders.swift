import Foundation

// MARK: - Payment Reminders
//
// Board Widget, the notification. The local notifications for what GET /expenses/upcoming lists: the reminder each
// rule asks for, one more the day after an unpaid due date, and "Recordarme mañana". Always 9:00 store time.

public struct PaymentReminder: Equatable, Sendable {
    public let id: String
    public let title: String
    public let body: String
    public let fireDate: Date
}

public enum PaymentReminders {
    /// iOS keeps 64 per app; the rest is room for the one-off expenses' reminders.
    public static let limit = 50

    /// What to ask GET /expenses/upcoming for. The owner's request without a store brings both stores and the general bills.
    public static func queries(role: StaffRole, storeId: String) -> [[String: String]] {
        switch role {
        case .owner: [ExpenseQuery.upcoming(locationId: nil, days: 60)]
        case .accountant: [ExpenseQuery.upcoming(locationId: storeId, days: 60), ExpenseQuery.upcoming(locationId: nil, general: true, days: 60)]
        case .manager: [ExpenseQuery.upcoming(locationId: storeId, days: 60)]
        default: []
        }
    }

    public static func snoozeId(_ occurrenceId: String) -> String { "\(occurrenceId):manana" }

    /// Every id `plan` may give one occurrence, to remove them when it's paid.
    public static func ids(of occurrenceId: String) -> [String] {
        [snoozeId(occurrenceId)] + (ReminderOption.all.compactMap { $0 } + [-1]).map { "\(occurrenceId):\($0)" }
    }

    public static func plan(_ items: [UpcomingExpense], snoozes: Snoozes, storeNames: [String: String], showsAmounts: Bool, now: Date) -> [PaymentReminder] {
        let all = items.flatMap { item -> [PaymentReminder] in
            let body = body(item, store: storeNames[item.locationId ?? ""], showsAmounts: showsAmounts)
            let wake = snoozes.wakeDate(of: item.id)
            var found: [PaymentReminder] = []
            if let wake { found.append(.init(id: snoozeId(item.id), title: "Por pagar", body: "\(item.name) · \(body)", fireDate: wake)) }
            if isPaidPayroll(item, today: .today(now: now)) { return [] }
            guard let remind = item.remind else { return found }
            let isCharge = item.autoPaid && item.kind == .fixed
            for days in isCharge ? [0] : [remind.daysBefore, -1] {
                guard let fire = ReminderOption.fireDate(due: item.dueDate, daysBefore: days), fire != wake else { continue }
                found.append(.init(id: "\(item.id):\(days)", title: isCharge ? chargeTitle(item.name)
                                       : title(item.name, isPayroll: item.kind == .payroll, due: item.dueDate, daysBefore: days),
                                   body: body, fireDate: fire))
            }
            return found
        }
        return Array(all.filter { $0.fireDate > now }.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(limit))
    }

    /// An empty payroll whose week is over is already paid.
    static func isPaidPayroll(_ item: UpcomingExpense, today: StoreDay) -> Bool {
        item.kind == .payroll && item.payroll?.isEmpty == true && item.periodEnd < today
    }

    static let general = "General del negocio"
    static func chargeTitle(_ name: String) -> String { "\(name): se cobra hoy" }

    static func title(_ name: String, isPayroll: Bool, due: StoreDay, daysBefore: Int) -> String {
        switch daysBefore {
        case -1: isPayroll ? "Falta pagar la nómina de ayer" : "\(name) venció ayer"
        case 0: isPayroll ? "Hoy toca pagar la nómina" : "\(name) vence hoy"
        default: isPayroll ? "La nómina se paga el \(due.fullText)" : "\(name) vence el \(due.fullText)"
        }
    }

    /// No money, whatever the setting: iOS keeps a pending notification on disk, and wages never go there.
    static func payrollBody(from: StoreDay, to: StoreDay, people: Int?, place: String) -> String {
        var parts = ["Semana del \(RecurringDraft.span(from, to))"]
        if let people, people > 0 { parts.append(people == 1 ? "1 persona" : "\(people) personas") }
        return (parts + [place]).joined(separator: " · ") + ". Toca para revisar y pagar."
    }

    static func billBody(amount: Decimal?, isEstimate: Bool, vendor: String?, place: String, isCharge: Bool) -> String {
        var parts: [String] = []
        if let amount { parts.append((isEstimate ? "~" : "") + ExpenseFormat.money(amount)) }
        if let vendor = vendor?.trimmingCharacters(in: .whitespacesAndNewlines), !vendor.isEmpty { parts.append(vendor) }
        return (parts + [place]).joined(separator: " · ") + (isCharge ? ". No tienes que registrarlo." : ". Toca para registrar el pago.")
    }

    private static func body(_ item: UpcomingExpense, store: String?, showsAmounts: Bool) -> String {
        let place = item.locationId == nil ? general : store ?? "Sucursal"
        if item.kind == .payroll { return payrollBody(from: item.periodStart, to: item.periodEnd, people: item.payroll?.count, place: place) }
        return billBody(amount: showsAmounts && item.type != .payroll ? item.amount : nil, isEstimate: item.amountIsEstimate, vendor: item.vendor, place: place,
                        isCharge: item.autoPaid && item.kind == .fixed)
    }
}
