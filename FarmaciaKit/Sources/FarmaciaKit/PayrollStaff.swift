import Foundation

// MARK: - Nómina "Por persona" (S23 step 5, D7)
//
// The payroll editor's people: who works at this store (plus fixed salaries whose
// home is here), each one's pay mode from GET /expenses/payroll-config (one row per
// person for every store), last closed week from GET /labor/payroll-summary, the
// "≈ $X por semana" line, and the PUT body with the changed people only.

/// One person in PUT /expenses/payroll-config: fields left out keep their stored value.
public struct PayrollConfigChange: Encodable, Equatable, Sendable {
    public let teamMemberId: String
    public var included: Bool?
    public var mode: PayrollPerson.Mode?
    public var fixedAmount: Decimal?
    public var homeLocationId: String?

    public init(teamMemberId: String, included: Bool? = nil, mode: PayrollPerson.Mode? = nil, fixedAmount: Decimal? = nil,
                homeLocationId: String? = nil) {
        self.teamMemberId = teamMemberId
        self.included = included
        self.mode = mode
        self.fixedAmount = fixedAmount
        self.homeLocationId = homeLocationId
    }

    private enum CodingKeys: String, CodingKey { case teamMemberId, included, mode, fixedAmount, homeLocationId }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(teamMemberId, forKey: .teamMemberId)
        try c.encodeIfPresent(included, forKey: .included)
        try c.encodeIfPresent(mode?.rawValue, forKey: .mode)
        try c.encodeIfPresent(fixedAmount, forKey: .fixedAmount)
        try c.encodeIfPresent(homeLocationId, forKey: .homeLocationId)
    }
}

public struct PayrollStaff: Sendable {
    public struct Store: Equatable, Sendable {
        public let id: String
        public let name: String
        public init(id: String, name: String) { self.id = id; self.name = name }
    }

    public struct Setting: Equatable, Sendable {
        public var included: Bool
        /// `.hours` or `.fixed` (an unknown server mode reads as hours, like the server).
        public var mode: PayrollPerson.Mode
        public var fixedAmountText: String
        public var homeLocationId: String?
    }

    struct Person: Sendable {
        let id: String
        let name: String
        let rate: Decimal?
        /// Last closed week; nil when payroll-summary failed.
        let minutesHere: Int?
        let costHere: Decimal?
        let elsewhere: [(name: String, minutes: Int)]
        var original: Setting
        var setting: Setting
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let initials: String
        public let facts: String
        public let amountText: String
        public let isOn: Bool
        public let isFixed: Bool
        public let fixedAmountText: String
        public let homeLocationId: String?
    }

    var people: [Person]
    public let storeId: String
    /// "Se carga a": the stores the caller can access.
    public let stores: [Store]
    /// Weekly ("por semana") or biweekly ("por quincena").
    public var freq: RecurringFrequency

    public static func make(members: [TeamMemberRecord], config: [PayrollConfigRow], summaries: [PayrollSummaryRecord],
                            storeId: String, stores: [Store], freq: RecurringFrequency) -> PayrollStaff {
        let rows = Dictionary(config.map { ($0.teamMemberId, $0) }) { first, _ in first }
        let weeks = Dictionary(summaries.map { ($0.teamMemberId, $0) }) { first, _ in first }
        let people = members
            .filter { $0.status != "INACTIVE" }
            .filter { member in
                let row = rows[member.id]
                return member.works(at: storeId) || (row?.mode == .fixed && row?.homeLocationId == storeId)
            }
            .sorted { $0.fullName.compare($1.fullName, locale: MonthYear.locale) == .orderedAscending }
            .map { member -> Person in
                let row = rows[member.id]
                let setting = Setting(included: row?.included ?? true, mode: row?.mode == .fixed ? .fixed : .hours,
                                      fixedAmountText: row?.fixedAmount.map { "\($0)" } ?? "", homeLocationId: row?.homeLocationId)
                let week = weeks[member.id]
                let here = week?.stores.first { $0.locationId == storeId }
                let others = (week?.stores ?? []).filter { $0.locationId != storeId && $0.workedMinutes > 0 }.map {
                    (name: PayrollEntry.shortStore($0.locationName ?? PayrollSummaryRecord.unknownStoreName), minutes: $0.workedMinutes)
                }
                return Person(id: member.id, name: member.fullName.isEmpty ? member.givenName : member.fullName,
                              rate: week.map(\.hourlyRate).flatMap { $0 > 0 ? $0 : nil },
                              minutesHere: week.map { _ in here?.workedMinutes ?? 0 }, costHere: here?.cost,
                              elsewhere: others, original: setting, setting: setting)
            }
        return PayrollStaff(people: people, storeId: storeId, stores: stores, freq: freq)
    }

    // MARK: Edits

    public mutating func setIncluded(_ id: String, _ on: Bool) { edit(id) { $0.included = on } }

    /// Sueldo fijo starts charged to this store when the person has no home yet.
    public mutating func setMode(_ id: String, _ mode: PayrollPerson.Mode) {
        let store = storeId
        edit(id) {
            $0.mode = mode
            if mode == .fixed, $0.homeLocationId == nil { $0.homeLocationId = store }
        }
    }

    public mutating func setHome(_ id: String, _ home: String) { edit(id) { $0.homeLocationId = home } }
    public mutating func setFixedAmount(_ id: String, _ text: String) { edit(id) { $0.fixedAmountText = text } }

    /// After PUT /expenses/payroll-config went through: what's on screen is now what's stored.
    public mutating func markSaved() {
        for i in people.indices { people[i].original = people[i].setting }
    }

    private mutating func edit(_ id: String, _ change: (inout Setting) -> Void) {
        guard let i = people.firstIndex(where: { $0.id == id }) else { return }
        change(&people[i].setting)
    }

    // MARK: Words

    private var perText: String { freq == .biweekly ? "por quincena" : "por semana" }

    private func storeName(_ id: String?) -> String {
        stores.first { $0.id == id }?.name ?? "otra sucursal"
    }

    /// A fixed salary is charged whole to its home store; elsewhere it doesn't count here.
    private func countsHere(_ p: Person) -> Bool {
        p.setting.included && !(p.setting.mode == .fixed && p.setting.homeLocationId != storeId)
    }

    private func amount(_ p: Person) -> Decimal? {
        p.setting.mode == .fixed ? ExpenseDraft.amount(from: p.setting.fixedAmountText) : p.costHere
    }

    public var rows: [Row] {
        people.map { p in
            let s = p.setting
            let fixed = s.mode == .fixed
            let facts: String
            let amountText: String
            if !s.included {
                facts = "No se incluye en ninguna nómina"
                amountText = ""
            } else if fixed {
                let here = countsHere(p)
                facts = here ? "Sueldo fijo \(perText) · todo se carga a \(storeName(storeId))"
                    : "Sueldo fijo · se paga en la nómina de \(storeName(s.homeLocationId))"
                amountText = here ? amount(p).map(ExpenseFormat.money) ?? "—" : "—"
            } else {
                var text = p.rate.map { "\(ExpenseFormat.money($0)) por hora" } ?? "Por horas"
                if let minutes = p.minutesHere {
                    if minutes == 0 && p.elsewhere.isEmpty {
                        text += " · última semana sin turnos aún"
                    } else {
                        text += " · última semana \(ExpenseFormat.hours(minutes: minutes))"
                        if !p.elsewhere.isEmpty {
                            text += " aquí " + p.elsewhere.map { "(+\(ExpenseFormat.hours(minutes: $0.minutes)) en \($0.name))" }
                                .joined(separator: " ")
                        }
                    }
                }
                facts = text
                amountText = p.costHere.flatMap { $0 > 0 ? "~" + ExpenseFormat.money($0) : nil } ?? "—"
            }
            return Row(id: p.id, name: p.name, initials: Self.initials(p.name), facts: facts, amountText: amountText,
                       isOn: s.included, isFixed: s.included && fixed, fixedAmountText: s.fixedAmountText,
                       homeLocationId: s.homeLocationId)
        }
    }

    private var counted: [Person] { people.filter(countsHere) }

    /// "≈ $4,004.60 por semana · 4 personas": the amounts shown, people included here.
    public var estimateText: String {
        let total = counted.reduce(Decimal(0)) { $0 + (amount($1) ?? 0) }
        return "≈ \(ExpenseFormat.money(total)) \(perText) · \(Self.people(counted.count))"
    }

    public var estimate: (people: Int, amount: Decimal) {
        (counted.count, counted.reduce(Decimal(0)) { $0 + (amount($1) ?? 0) })
    }

    /// The list row's "5 personas (4 por horas, 1 sueldo fijo)".
    public var crewText: String {
        let fixed = counted.filter { $0.setting.mode == .fixed }.count
        return "\(Self.people(counted.count)) (\(counted.count - fixed) por horas, \(fixed) sueldo fijo)"
    }

    private static func people(_ n: Int) -> String { n == 1 ? "1 persona" : "\(n) personas" }

    /// Every fixed salary (on or off) needs an amount above zero (the server refuses the whole PUT otherwise).
    public var canSave: Bool {
        people.allSatisfy { $0.setting.mode != .fixed || ExpenseDraft.amount(from: $0.setting.fixedAmountText) != nil }
    }

    /// The changed people only, each with its changed fields only.
    public var changes: [PayrollConfigChange] {
        people.compactMap { p in
            let a = p.original, b = p.setting
            var change = PayrollConfigChange(teamMemberId: p.id)
            if a.included != b.included { change.included = b.included }
            if a.mode != b.mode { change.mode = b.mode }
            let amount = ExpenseDraft.amount(from: b.fixedAmountText)
            if b.mode == .fixed, let amount, amount != ExpenseDraft.amount(from: a.fixedAmountText) { change.fixedAmount = amount }
            if a.homeLocationId != b.homeLocationId { change.homeLocationId = b.homeLocationId }
            return change == PayrollConfigChange(teamMemberId: p.id) ? nil : change
        }
    }

    /// "Jaquelín Perez Asencion" → "JP"; "Maria Dolores Santamaria" → "DS" (a leading María is part of a double name).
    static func initials(_ name: String) -> String {
        var words = name.split(separator: " ")
        if words.count > 2, words[0].folding(options: .diacriticInsensitive, locale: nil).lowercased() == "maria" {
            words.removeFirst()
        }
        return words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
    }
}
