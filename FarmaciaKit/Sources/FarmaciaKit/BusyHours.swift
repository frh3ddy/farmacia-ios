import Foundation

// MARK: - Busy Hours
//
// GET /inventory/reports/busy-hours: distinct orders per weekday × hour, in the
// API's `timezone`. Only non-empty cells come back; the rest are 0. The grid
// spans the hours that had any order and runs Monday-first.
public struct BusyHours: Equatable, Sendable {
    public struct Cell: Decodable, Equatable, Sendable {
        public let dayOfWeek: Int // 0 = Sunday
        public let hour: Int
        public let orders: Int
        public init(dayOfWeek: Int, hour: Int, orders: Int) {
            self.dayOfWeek = dayOfWeek
            self.hour = hour
            self.orders = orders
        }
    }

    public struct Response: Decodable, Equatable, Sendable {
        public let timezone: String
        public let cells: [Cell]
        public init(timezone: String, cells: [Cell]) {
            self.timezone = timezone
            self.cells = cells
        }
    }

    public struct Day: Equatable, Sendable {
        public let dayOfWeek: Int
        public let label: String
    }

    /// One of the busiest hours: "Sábado, 11 a 12 h".
    public struct Slot: Equatable, Sendable {
        public let when: String
        public let orders: Int
    }

    private static let names = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
    public let days = [1, 2, 3, 4, 5, 6, 0].map { Day(dayOfWeek: $0, label: String(names[$0].prefix(3))) }
    public let hours: [Int]
    private let cells: [Cell]
    private let busiest: Int

    public init(cells: [Cell]) {
        self.cells = cells.filter { $0.orders > 0 }
        busiest = self.cells.map(\.orders).max() ?? 0
        let all = self.cells.map(\.hour)
        hours = all.min().map { Array($0...all.max()!) } ?? []
    }

    public var isEmpty: Bool { cells.isEmpty }

    public func orders(day: Int, hour: Int) -> Int {
        cells.first { $0.dayOfWeek == day && $0.hour == hour }?.orders ?? 0
    }

    public static let toneCount = 5

    /// How dark a slot is painted, 0 (no or few orders) to 4 (the busiest).
    public func tone(day: Int, hour: Int) -> Int {
        orders(day: day, hour: hour) * Self.toneCount / (busiest + 1)
    }

    /// The three busiest slots. Equal counts: Monday-first (Sunday last), then the earlier hour, so
    /// the order never reshuffles.
    public var topSlots: [Slot] {
        let mondayFirst = { (day: Int) in (day + 6) % 7 }
        return cells.sorted {
            ($1.orders, mondayFirst($0.dayOfWeek), $0.hour) < ($0.orders, mondayFirst($1.dayOfWeek), $1.hour)
        }.prefix(3).map { slot(day: $0.dayOfWeek, hour: $0.hour) }
    }

    public func slot(day: Int, hour: Int) -> Slot {
        let name = Self.names[day]
        return Slot(when: "\(name.prefix(1).uppercased())\(name.dropFirst()), \(Self.span(hour))", orders: orders(day: day, hour: hour))
    }

    /// "34% de los pedidos del lunes"; nil for an hour without orders. No average per week: the
    /// API doesn't say whether Square's history covers the whole period.
    public func share(day: Int, hour: Int) -> String? {
        let orders = orders(day: day, hour: hour)
        guard orders > 0 else { return nil }
        let all = cells.filter { $0.dayOfWeek == day }.reduce(0) { $0 + $1.orders }
        let percent = Int((Double(orders) / Double(all) * 100).rounded())
        return "\(percent == 0 ? "Menos de 1" : "\(percent)")% de los pedidos del \(Self.names[day])"
    }

    /// An hour's row for VoiceOver, so the grid isn't color alone: "9 a 10 h: lunes 67, martes 56".
    public func spoken(hour: Int) -> String {
        let counts = days.compactMap { day in
            let orders = orders(day: day.dayOfWeek, hour: hour)
            return orders > 0 ? "\(Self.names[day.dayOfWeek]) \(orders)" : nil
        }
        return "\(Self.span(hour)): \(counts.isEmpty ? "sin pedidos" : counts.joined(separator: ", "))"
    }

    private static func span(_ hour: Int) -> String { "\(hour) a \(hour + 1) h" }

    /// "Hora de Ciudad de México": the grid's hours are the API's time zone, named by its city (the
    /// id's last part, Spanish where it differs).
    public static func caption(timezone: String) -> String {
        let city = timezone.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? timezone
        let spanish = ["Mexico City": "Ciudad de México"]
        return "Hora de \(spanish[city] ?? city)"
    }
}

// MARK: - Busy Hours Load
//
// What the card and report show: a refresh of the same store and period keeps the grid
// (and keeps it if the refresh fails); another store or period clears it, so the wrong
// grid is never on screen; no store selected is its own state, not a failure.
public struct BusyHoursLoad: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case loading, noStore, failed
        case loaded(BusyHours.Response)
    }

    /// One load's store and period. `finish` applies an answer only for the current store and
    /// period, so a slow answer for an earlier one never lands; answers for the same store and
    /// period carry the same data, so any of them may land (a cancelled refresh can't strand
    /// the first load's answer).
    public struct Ticket: Equatable, Sendable {
        let locationId: String
        let days: Int
    }

    public private(set) var state: State = .loading
    private var current: Ticket?
    /// Loads still running for `current`: a failure shows only when none is left to answer.
    private var inFlight = 0

    public init() {}

    /// Starts a load and returns its ticket; nil when there's nothing to fetch (no store selected).
    public mutating func begin(locationId: String?, days: Int) -> Ticket? {
        guard let locationId else {
            current = nil
            inFlight = 0
            state = .noStore
            return nil
        }
        let next = Ticket(locationId: locationId, days: days)
        inFlight = next == current ? inFlight + 1 : 1
        // A refresh keeps the grid until the new one lands; another store or period clears it.
        if case .loaded = state, next == current { return next }
        current = next
        state = .loading
        return next
    }

    /// The load for `ticket` was cancelled (its view went away) and will never answer.
    public mutating func cancel(_ ticket: Ticket) {
        guard ticket == current, inFlight > 0 else { return }
        inFlight -= 1 // not a failure: the next appearance loads again
    }

    /// The answer for `ticket`; nil when it failed.
    public mutating func finish(_ response: BusyHours.Response?, for ticket: Ticket) {
        guard ticket == current else { return } // another store or period (or no store) owns the screen
        inFlight = max(0, inFlight - 1)
        if let response {
            state = .loaded(response)
        } else if case .loaded = state {
            return // a failed refresh keeps the last grid
        } else if inFlight == 0 {
            state = .failed // only once no other load for this store and period can still answer
        }
    }
}
