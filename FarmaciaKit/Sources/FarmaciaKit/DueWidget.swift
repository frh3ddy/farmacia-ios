import Foundation

// MARK: - Due Widget
//
// Board Widget: Por pagar on the home and lock screens. The app saves this after reading GET /expenses/upcoming; the
// widget has no session, so it only shows what was saved and says when. Payroll goes without its amount: this is
// written to disk, and wages never are.

public struct DueWidget: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Sendable {
        let id: String
        let name: String
        /// yyyy-MM-dd
        let due: String
        let storeId: String?
        let amount: Decimal?
        let isEstimate: Bool
        let isPayroll: Bool
        let hiddenUntil: Date?
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let when: String
        public let tone: Tone
        /// Empty for payroll.
        public let amount: String
    }

    public struct Reading: Equatable, Sendable {
        public let store: String
        /// Due in the next 7 days, overdue ones too.
        public let count: Int
        public let first: String
        public let firstTone: Tone
        /// The first three, whenever they fall due.
        public let rows: [Row]
        public let total: String
        public let age: String
        public let isStale: Bool
        public let lockLines: [String]
    }

    var items: [Item]
    let storeNames: [String: String]
    let savedAt: Date

    public init(_ upcoming: [UpcomingExpense], snoozes: Snoozes, storeNames: [String: String], now: Date) {
        let today = StoreDay.today(now: now)
        items = upcoming.filter { !PaymentReminders.isPaidPayroll($0, today: today) }.sorted { ($0.dueDate, $0.name) < ($1.dueDate, $1.name) }.map {
            let isPayroll = $0.kind == .payroll
            return Item(id: $0.id, name: isPayroll ? "Nómina \($0.periodStart.rangeText(to: $0.periodEnd))" : $0.name, due: $0.dueDate.string,
                        storeId: $0.locationId, amount: isPayroll ? nil : $0.amount, isEstimate: $0.amountIsEstimate, isPayroll: isPayroll,
                        hiddenUntil: snoozes.wakeDate(of: $0.id))
        }
        self.storeNames = storeNames.mapValues(Self.short)
        savedAt = now
    }

    public func without(_ occurrenceId: String) -> DueWidget {
        var copy = self
        copy.items.removeAll { $0.id == occurrenceId }
        return copy
    }

    /// `storeId` nil: both stores. One store brings the general bills too, as Gastos does.
    public func reading(storeId: String?, showsLockAmounts: Bool, now: Date) -> Reading {
        let today = StoreDay.today(now: now)
        let shown = items.compactMap { item -> (item: Item, days: Int)? in
            guard storeId == nil || item.storeId == nil || item.storeId == storeId, item.hiddenUntil.map({ $0 <= now }) ?? true,
                  let due = StoreDay(item.due) else { return nil }
            return (item, today.days(until: due))
        }
        let week = shown.filter { $0.days <= 7 }
        let age = StoreDay.today(now: savedAt).days(until: today)
        let time = DisplayDate.time(savedAt, timeZone: Self.calendar.timeZone)
        let isStale = age >= 2
        var lock = shown.prefix(2).map { item, days in
            let line = "\(item.isPayroll ? "Nómina" : item.name) \(Self.when(days))"
            return showsLockAmounts && !Self.money(item).isEmpty ? "\(line) · \(Self.money(item))" : line
        }
        if isStale { lock = Array(lock.prefix(1)) + ["Abre la app"] }
        return Reading(
            store: storeId.map { storeNames[$0] ?? "Sucursal" } ?? "Las dos",
            count: week.count,
            first: shown.first.map { "\($0.item.name) \($0.days < 0 ? "venció hace \(-$0.days) d" : Self.when($0.days))" } ?? "Nada por pagar",
            firstTone: shown.first.map { Self.tone($0.days) } ?? .neutral,
            rows: shown.prefix(3).map { item, days in
                let place = item.storeId.map { storeNames[$0] ?? "Sucursal" } ?? "Negocio"
                return Row(id: item.id, name: storeId == nil ? "\(item.name) · \(place)" : item.name, when: Self.when(days), tone: Self.tone(days), amount: Self.money(item))
            },
            total: Self.total(week.map(\.item)),
            age: isStale ? "Abre la app · datos del \(StoreDay.today(now: savedAt).shortText)" : age == 1 ? "act. ayer \(time)" : "act. \(time)",
            isStale: isStale,
            lockLines: lock.isEmpty ? ["Nada por pagar"] : lock)
    }

    /// The app group of the app and of its ".widget" extension.
    public static func group(bundleId: String) -> String {
        "group." + (bundleId.hasSuffix(".widget") ? String(bundleId.dropLast(".widget".count)) : bundleId)
    }

    /// When the text changes without a new reading: each store midnight, and 9:00, when a snooze ends. One week.
    public static func moments(from now: Date) -> [Date] {
        var found = [now]
        for hour in [0, 9] {
            var last = now
            for _ in 0..<7 {
                guard let next = calendar.nextDate(after: last, matching: DateComponents(hour: hour, minute: 0, second: 0), matchingPolicy: .nextTime) else { break }
                found.append(next)
                last = next
            }
        }
        return found.sorted()
    }

    public static func short(_ name: String) -> String { name.hasPrefix("Farmacia ") ? String(name.dropFirst("Farmacia ".count)) : name }
    private static func when(_ days: Int) -> String { days < 0 ? "venció" : days == 0 ? "hoy" : days == 1 ? "mañana" : "en \(days) d" }
    private static func tone(_ days: Int) -> Tone { days < 0 ? .critical : days <= 2 ? .caution : .neutral }

    private static func money(_ item: Item) -> String {
        item.amount.map { (item.isEstimate ? "~" : "") + ExpenseFormat.money($0) } ?? (item.isPayroll ? "" : "sin monto")
    }

    private static func total(_ items: [Item]) -> String {
        let sum = items.reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        let unknown = items.filter { $0.amount == nil && !$0.isPayroll }.count
        var parts = sum > 0 ? [ExpenseFormat.money(sum)] : []
        if items.contains(where: \.isPayroll) { parts.append("nómina") }
        if unknown > 0 { parts.append("\(unknown) sin monto") }
        return parts.isEmpty ? "" : parts.joined(separator: " + ") + " · 7 días"
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return calendar
    }()
}
