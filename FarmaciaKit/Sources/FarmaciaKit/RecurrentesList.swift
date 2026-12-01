import Foundation

// MARK: - Recurrentes list (S23 step 4, D4–D6, D8)
//
// GET /expenses/recurring (store, plus scope=general for owner and accountant)
// and GET /expenses/upcoming?days=366 become the list's rows, their order and
// the "≈ $X al mes" of each section. Today is injected (store clock).

public struct RecurrentesList: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let initials: String
        public let name: String
        public let rule: String
        public let remind: String
        public let amountText: String
        /// "Próximo: …"; nil while paused.
        public let nextText: String?
        public let isPaused: Bool
        /// Owner and accountant open the editor; the manager's rows aren't buttons (D8).
        public let isEditable: Bool
    }

    public struct Section: Equatable, Sendable {
        public let rows: [Row]
        /// "≈ $27,497.27 al mes"; nil for an empty section.
        public let monthlyText: String?
    }

    /// "Activos": the store's rules.
    public let active: Section
    /// "Generales del negocio" (D6): owner and accountant, only when there are some.
    public let general: Section?

    public var isEmpty: Bool { active.rows.isEmpty && general == nil }

    /// `crew`: "5 personas (4 por horas, 1 sueldo fijo)" from payroll-config, owner and accountant only.
    public static func make(rules: [RecurringRule], general: [RecurringRule], upcoming: [UpcomingExpense], role: StaffRole,
                            today: StoreDay, crew: String? = nil) -> RecurrentesList {
        let canEdit = role == .owner || role == .accountant
        let shared = canEdit ? section(general, upcoming: upcoming, canEdit: true, today: today, crew: nil) : nil
        return RecurrentesList(active: section(rules, upcoming: upcoming, canEdit: canEdit, today: today, crew: crew),
                               general: shared?.rows.isEmpty == false ? shared : nil)
    }

    // MARK: Sections

    private static func section(_ rules: [RecurringRule], upcoming: [UpcomingExpense], canEdit: Bool, today: StoreDay,
                                crew: String?) -> Section {
        let items = rules.map { rule in
            (rule: rule, next: rule.paused ? nil : nextDue(rule, upcoming: upcoming, today: today), estimate: estimate(rule, upcoming))
        }
        let ordered = items.sorted { a, b in
            if a.rule.paused != b.rule.paused { return !a.rule.paused }
            switch (a.next, b.next) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.rule.name.compare(b.rule.name, locale: MonthYear.locale) == .orderedAscending
            }
        }
        let rows = ordered.map { row($0.rule, next: $0.next, estimate: $0.estimate, canEdit: canEdit, today: today, crew: crew) }
        var total = Decimal(0)
        for item in items where !item.rule.paused {
            let amount = item.rule.kind == .fixed ? item.rule.amount : item.estimate
            if let amount { total += amount * perMonth(item.rule.freq) }
        }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &total, 2, .plain)
        return Section(rows: rows, monthlyText: rules.isEmpty ? nil : "≈ \(ExpenseFormat.money(rounded)) al mes")
    }

    /// D5: 52/12 for Semanal, 26/12 for Quincenal.
    private static func perMonth(_ freq: RecurringFrequency) -> Decimal {
        switch freq {
        case .weekly: Decimal(52) / 12
        case .biweekly: Decimal(26) / 12
        case .monthly: 1
        case .bimonthly: Decimal(1) / 2
        case .yearly: Decimal(1) / 12
        case .unknown: 0
        }
    }

    // MARK: Rows

    private static func row(_ rule: RecurringRule, next: StoreDay?, estimate: Decimal?, canEdit: Bool, today: StoreDay,
                            crew: String?) -> Row {
        var line = RecurringSchedule(rule: rule, today: today).line
        if rule.autoPaid { line += " · domiciliado" }
        if let vendor = rule.vendor, !vendor.isEmpty { line += " · \(vendor)" }
        if rule.kind == .payroll, canEdit, let crew { line += " · \(crew)" }

        let remind: String
        if rule.paused { remind = "En pausa: no aparece en Por pagar" }
        else if rule.autoPaid { remind = "Aviso cuando se cobre" }
        else if let days = rule.remindDaysBefore,
                let label = RecurringDraft.reminderOptions.first(where: { $0.value == days })?.label {
            remind = "Aviso " + label.lowercased()
        } else { remind = "Sin aviso" }

        let amountText: String = switch rule.kind {
        case .payroll: "De Square"
        case .varies: estimate.map { "~" + ExpenseFormat.money($0) } ?? "Varía"
        default: rule.amount.map(ExpenseFormat.money) ?? "Varía"
        }

        let nextText = next.map { day in
            "Próximo: " + (day < today ? "venció \(day.shortText)" : day == today ? "hoy" : day.shortText)
        }
        return Row(id: rule.id, initials: initials(rule.name), name: rule.name + (rule.paused ? " · en pausa" : ""), rule: line,
                   remind: remind, amountText: amountText, nextText: nextText, isPaused: rule.paused, isEditable: canEdit)
    }

    /// The rule's earliest unpaid occurrence; a payroll week with nobody left to pay is skipped (paid today).
    /// Nothing usable: the first due date after today from the rule itself.
    private static func nextDue(_ rule: RecurringRule, upcoming: [UpcomingExpense], today: StoreDay) -> StoreDay? {
        if let first = open(rule, upcoming).map(\.dueDate).min() { return first }
        return RecurringSchedule.ruleDates(rule, today: today.adding(days: 1), count: 1).first
    }

    /// The rule's overdue occurrences in /upcoming (the editor's D2 warning).
    public static func overdue(_ rule: RecurringRule, upcoming: [UpcomingExpense], today: StoreDay) -> Int {
        upcoming.filter { $0.ruleId == rule.id && $0.dueDate < today }.count
    }

    /// Varía's estimate and payroll's amount, from /upcoming.
    public static func estimate(_ rule: RecurringRule, _ upcoming: [UpcomingExpense]) -> Decimal? {
        open(rule, upcoming).filter { $0.amount != nil }.min { $0.dueDate < $1.dueDate }?.amount
    }

    private static func open(_ rule: RecurringRule, _ upcoming: [UpcomingExpense]) -> [UpcomingExpense] {
        upcoming.filter { $0.ruleId == rule.id && !($0.kind == .payroll && $0.payroll?.isEmpty == true) }
    }

    /// "Luz (CFE)" → "CFE"; "Agua" → "AG"; "Nómina" → "NÓ".
    static func initials(_ name: String) -> String {
        if let open = name.firstIndex(of: "("), let close = name[open...].firstIndex(of: ")") {
            let inside = name[name.index(after: open)..<close]
            if (2...3).contains(inside.count), inside.allSatisfy(\.isUppercase) { return String(inside) }
        }
        return String(name.filter(\.isLetter).prefix(2)).uppercased()
    }
}
