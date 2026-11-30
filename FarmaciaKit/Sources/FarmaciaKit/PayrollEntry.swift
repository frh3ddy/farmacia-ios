import Foundation

// MARK: - Payroll entry (S22 step 4, D1–D2, ask 25)
//
// What "Nómina de" shows for one person and week, and how Guardar books it.
// The API response models for payroll-summary and payroll-config live elsewhere
// (parallel work); these inputs are the minimum this logic reads, so the app maps
// its decoded models onto them.

/// What GET /labor/payroll-summary says about one person and week.
public struct PayrollSummaryInput: Equatable, Sendable {
    public struct Store: Equatable, Sendable {
        public let locationId: String
        public let locationName: String
        public let workedMinutes: Int
        public let cost: Decimal

        public init(locationId: String, locationName: String, workedMinutes: Int, cost: Decimal) {
            self.locationId = locationId
            self.locationName = locationName
            self.workedMinutes = workedMinutes
            self.cost = cost
        }
    }

    public let teamMemberId: String
    public let name: String
    public let hourlyRate: Decimal?
    public let stores: [Store]

    public init(teamMemberId: String, name: String, hourlyRate: Decimal?, stores: [Store]) {
        self.teamMemberId = teamMemberId
        self.name = name
        self.hourlyRate = hourlyRate
        self.stores = stores
    }
}

/// GET /expenses/payroll-config reduced to the fixed salaries the caller can read. Empty for a manager (they can't
/// read it); the server books a fixed salary whole at its home store either way (ask 25).
public struct PayrollConfigInput: Equatable, Sendable {
    public struct Fixed: Equatable, Sendable {
        public let homeLocationId: String
        public let homeName: String?
        public let amount: Decimal?
        public init(homeLocationId: String, homeName: String?, amount: Decimal?) {
            self.homeLocationId = homeLocationId; self.homeName = homeName; self.amount = amount
        }
    }
    public struct Row: Equatable, Sendable {
        public let teamMemberId: String, mode: String, homeLocationId: String?, fixedAmount: String?
        public init(teamMemberId: String, mode: String, homeLocationId: String?, fixedAmount: String?) {
            self.teamMemberId = teamMemberId; self.mode = mode; self.homeLocationId = homeLocationId; self.fixedAmount = fixedAmount
        }
    }
    public let fixed: [String: Fixed]
    public init(fixed: [String: Fixed]) { self.fixed = fixed }
    /// The server treats a person as fixed only when the mode is FIXED and there is a home store.
    public init(rows: [Row], storeNames: [String: String]) {
        var fixed: [String: Fixed] = [:]
        for row in rows where row.mode == "FIXED" {
            guard let home = row.homeLocationId else { continue }
            fixed[row.teamMemberId] = Fixed(homeLocationId: home, homeName: storeNames[home],
                                            amount: row.fixedAmount.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) })
        }
        self.fixed = fixed
    }
}

public struct PayrollEntry: Sendable {
    public enum Route: Equatable, Sendable {
        /// Pay through the Por pagar occurrence (`POST /expenses/upcoming/:id/pay`).
        case occurrence(String)
        /// `POST /expenses/payroll`.
        case payrollEndpoint
    }

    public struct Line: Equatable, Sendable {
        public let locationId: String
        public let storeName: String
        public let minutes: Int
        public let amount: Decimal
        public let text: String
    }

    public let teamMemberId: String
    public let name: String
    public let week: ClosedRange<StoreDay>
    public let lines: [Line]
    public let route: Route
    private let locationId: String
    /// The `locationId` POST /expenses/payroll gets: nil books every store (or a fixed salary's home store).
    private let bookingStore: String?

    /// The person's total across the stores the caller can see.
    public var total: Decimal { lines.reduce(0) { $0 + $1.amount } }

    /// "Qué fue" for the sheet: "Nómina Jaquelín · 16 – 22 nov".
    public var fillText: String { "Nómina \(Self.firstName(name)) · \(week.lowerBound.rangeText(to: week.upperBound))" }

    /// payroll-summary gives the owner every store and anyone else only the current one, so a non-owner pays only
    /// this store's share and says so (`locationId`); the owner pays every store at once. A fixed salary is booked
    /// whole at the home store by the server.
    public static func make(summary: PayrollSummaryInput, upcoming: [UpcomingExpense], config: PayrollConfigInput,
                            week: ClosedRange<StoreDay>, locationId: String, role: StaffRole) -> PayrollEntry {
        let lines: [Line]
        let bookingStore: String?
        if let fixed = config.fixed[summary.teamMemberId] {
            let home = fixed.homeLocationId
            let name = fixed.homeName ?? summary.stores.first { $0.locationId == home }?.locationName ?? "su sucursal"
            let amount = fixed.amount ?? summary.stores.reduce(0) { $0 + $1.cost }
            var text = "Sueldo fijo · \(ExpenseFormat.money(amount))"
            if home != locationId { text += " · se registra en \(shortStore(name))" }
            // One token minute, like the server, so the split gives the home store the whole amount.
            lines = [Line(locationId: home, storeName: name, minutes: 1, amount: amount, text: text)]
            bookingStore = nil
        } else {
            bookingStore = role == .owner ? nil : locationId
            lines = summary.stores.filter { bookingStore == nil || $0.locationId == bookingStore }.map { store -> Line in
                let hours = ExpenseFormat.hours(minutes: store.workedMinutes)
                let here = store.locationId == locationId
                var text = "\(hours) en \(store.locationName)"
                if here, let rate = summary.hourlyRate { text += " × \(ExpenseFormat.money(rate))" }
                text += " · \(ExpenseFormat.money(store.cost))"
                if !here { text += " · se registra en \(shortStore(store.locationName))" }
                return Line(locationId: store.locationId, storeName: store.locationName, minutes: store.workedMinutes, amount: store.cost, text: text)
            }
        }
        let match = upcoming.first {
            $0.kind == .payroll && $0.locationId == locationId && $0.periodStart <= week.upperBound && $0.periodEnd >= week.lowerBound
                && ($0.payroll ?? []).contains { $0.teamMemberId == summary.teamMemberId }
        }
        return PayrollEntry(teamMemberId: summary.teamMemberId, name: summary.name, week: week, lines: lines,
                            route: match.map { .occurrence($0.id) } ?? .payrollEndpoint, locationId: locationId, bookingStore: bookingStore)
    }

    // MARK: Split

    /// `total` divided by minutes worked per store, to the cent (the server's largest-remainder `split`).
    public func split(total: Decimal) -> [(line: Line, amount: Decimal)] {
        let cents = Self.cents(total)
        let parts = ExpenseShare.split(cents, lines.map(\.minutes))
        return zip(lines, parts).map { ($0, Decimal($1) / 100) }
    }

    /// "$875.43 en Oriente y $174.17 en Lolita"; `total` nil keeps the Square figures.
    public func summary(total: Decimal?) -> String {
        let amounts = total.map { t in split(total: t).map { ($0.line, $0.amount) } } ?? lines.map { ($0, $0.amount) }
        let parts = amounts.map { "\(ExpenseFormat.money($0.1)) en \(Self.shortStore($0.0.storeName))" }
        return parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " y " + parts[parts.count - 1] : parts.first ?? ""
    }

    /// Where the money is booked, for the sheet's summary; nil when it's all at this store.
    public func storesText(total: Decimal?) -> String? {
        lines.count > 1 || lines.contains { $0.locationId != locationId } ? summary(total: total) : nil
    }

    // MARK: Bodies

    /// For `.occurrence`: the pay body with this person and the total.
    public func payRequest(date: StoreDay, reference: String?, total: Decimal? = nil, includeOtherStores: Bool? = nil,
                           clientRequestId: String) -> PayRequest? {
        guard case .occurrence = route else { return nil }
        return PayRequest(date: date.string, amount: nil, reference: reference, clientRequestId: clientRequestId,
                          people: [.init(teamMemberId: teamMemberId, amount: total ?? self.total)], includeOtherStores: includeOtherStores)
    }

    /// For `.payrollEndpoint`: the POST /expenses/payroll body.
    public func payrollRequest(date: StoreDay, reference: String?, total: Decimal? = nil, clientRequestId: String) -> CreatePayrollRequest? {
        guard route == .payrollEndpoint else { return nil }
        return CreatePayrollRequest(teamMemberId: teamMemberId, week: week, amount: total ?? self.total, date: date,
                                    reference: reference, locationId: bookingStore, clientRequestId: clientRequestId)
    }

    // MARK: Helpers

    private static func cents(_ amount: Decimal) -> Int {
        var scaled = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    private static func shortStore(_ name: String) -> String { name.hasPrefix("Farmacia ") ? String(name.dropFirst("Farmacia ".count)) : name }

    private static func firstName(_ full: String) -> String { full.split(separator: " ").first.map(String.init) ?? full }
}
