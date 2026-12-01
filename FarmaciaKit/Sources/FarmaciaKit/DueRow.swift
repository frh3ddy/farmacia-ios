import Foundation

// MARK: - Por pagar rows (S21 step 3)
//
// One row of the Por pagar card, from an occurrence in GET /expenses/upcoming
// and its rule in GET /expenses/recurring. "Today" is injected (store clock).
// Wording and tones follow docs/design/boards/Gastos.dc.html.

public struct DueRow: Equatable, Sendable, Identifiable {
    public enum Action: Equatable, Sendable {
        /// The Pagar button.
        case pay
        /// "Pago automático": the server books it by itself.
        case auto
        /// "Se paga al cerrar el domingo": the week isn't over, the API would refuse.
        case closesSunday
        case none
    }

    public struct SubLine: Equatable, Sendable {
        public let text: String
        public let amountText: String
    }

    public let id: String
    public let name: String
    public let whenText: String
    public let whenTone: Tone
    public let amountText: String
    /// What the header adds up: nil when there's no figure to count ("Sin estimado", payroll while Square is down).
    public let amount: Decimal?
    public let dueDate: StoreDay
    /// "No disponible" and "Sin estimado" are drawn muted, in the sans face.
    public let amountIsMuted: Bool
    public let meta: String
    public let note: String?
    public let action: Action
    public let subLines: [SubLine]
    public let isGeneral: Bool
    /// Payroll whose amount couldn't be read because Square is down.
    public let isPayrollUnavailable: Bool

    /// The server books an unpaid autoPaid bill by itself for this many days after it's due (ops AUTO_PAY_CATCH_UP_DAYS).
    static let autoCatchUpDays = 7
    /// The board writes the weekday for dates this close ("miércoles 25 nov"), and only these.
    static let weekdayWindow = 1...9

    public static func make(_ u: UpcomingExpense, rule: RecurringRule?, storeName: String, today: StoreDay, unavailable: Bool) -> DueRow {
        let days = today.days(until: u.dueDate)
        let isPayroll = u.kind == .payroll
        let squareDown = isPayroll && unavailable
        let booksItself = u.autoPaid && days >= -autoCatchUpDays

        let action: Action
        if squareDown { action = .none }
        else if isPayroll && u.amountIsEstimate { action = .closesSunday }
        else if booksItself { action = .auto }
        else { action = .pay }

        let amountText: String
        let muted: Bool
        if let amount = u.amount, !squareDown {
            let approximate = u.kind == .varies || u.amountIsEstimate
            amountText = (approximate ? "~" : "") + ExpenseFormat.money(amount)
            muted = false
        } else {
            amountText = isPayroll ? "No disponible" : "Sin estimado"
            muted = true
        }

        let people = squareDown ? [] : (u.payroll ?? [])
        let name = isPayroll ? "Nómina de \(storeName) · \(u.periodStart.rangeText(to: u.periodEnd))" : u.name

        return DueRow(
            id: u.id, name: name,
            whenText: whenText(days: days, due: u.dueDate, booksItself: booksItself),
            whenTone: days < 0 ? .critical : days <= 3 ? .caution : .neutral,
            amountText: amountText, amount: muted ? nil : u.amount, dueDate: u.dueDate, amountIsMuted: muted,
            meta: meta(u, rule: rule, booksItself: booksItself, overdueDays: -days, people: people.count, squareDown: squareDown),
            note: squareDown && u.hasPayments == true ? "Ya tiene pagos · se confirma cuando vuelva Square" : nil,
            action: action,
            subLines: people.map { SubLine(text: "\(shortName($0.name)) · \($0.mode == .fixed ? "fijo" : ExpenseFormat.hours(minutes: $0.minutes))",
                                           amountText: ExpenseFormat.money($0.amount)) },
            isGeneral: u.locationId == nil, isPayrollUnavailable: squareDown)
    }

    private static func whenText(days: Int, due: StoreDay, booksItself: Bool) -> String {
        if days < 0 { return "Venció hace \(-days) \(days == -1 ? "día" : "días") · \(due.shortText)" }
        if days == 0 { return "Vence hoy" }
        let date = weekdayWindow.contains(days) ? due.longText : due.shortText
        if booksItself { return "Se cobra el \(date)" }
        return "Vence \(days == 1 ? "mañana" : "en \(days) días") · \(date)"
    }

    private static func meta(_ u: UpcomingExpense, rule: RecurringRule?, booksItself: Bool, overdueDays: Int, people: Int, squareDown: Bool) -> String {
        var parts: [String] = []
        if let rule {
            let when = frequency(rule)
            if !when.isEmpty { parts.append(when) }
        }
        if u.kind == .payroll {
            if squareDown { parts.append("sin las horas de Square") }
            else if people > 0 { parts.append("\(people) \(people == 1 ? "persona" : "personas")" + (u.amountIsEstimate ? " · estimado" : "")) }
        } else {
            if rule?.periodRule == .billMonths { parts.append("recibo de \(u.periodStart.monthsText(to: u.periodEnd))") }
            if let vendor = u.vendor, !vendor.isEmpty { parts.append(vendor) }
            if u.kind == .varies && u.amount != nil { parts.append("estimado de los últimos 3 recibos") }
            if u.autoPaid { parts.append("domiciliado") }
            if u.autoPaid && !booksItself { parts.append("no se cobró solo") }
            if u.locationId == nil { parts.append("Del negocio") }
        }
        return parts.joined(separator: " · ")
    }

    /// "Mensual · día 20", "Semanal · lunes", "Cada 2 meses · día 25".
    private static func frequency(_ rule: RecurringRule) -> String {
        let name: String
        switch rule.freq {
        case .weekly: name = "Semanal"
        case .biweekly: name = "Cada 2 semanas"
        case .monthly: name = "Mensual"
        case .bimonthly: name = "Cada 2 meses"
        case .yearly: name = "Anual"
        case .unknown: return ""
        }
        switch rule.freq {
        case .weekly, .biweekly:
            guard let weekday = rule.weekday, StoreDay.weekdayNames.indices.contains(weekday) else { return name }
            return "\(name) · \(StoreDay.weekdayNames[weekday])"
        default:
            return rule.dayOfMonth.map { "\(name) · día \($0)" } ?? name
        }
    }

    /// "Jaquelín Pérez" → "Jaquelín"; "María Dolores Santamaria" → "Dolores" (a leading María is part of a double name).
    private static func shortName(_ full: String) -> String {
        let words = full.split(separator: " ").map(String.init)
        guard let first = words.first else { return full }
        if words.count > 2, first.folding(options: .diacriticInsensitive, locale: nil).lowercased() == "maria" { return words[1] }
        return first
    }
}

// MARK: - Spanish dates and amounts

extension StoreDay {
    public static let weekdayNames = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
    static let monthAbbreviations = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

    /// "20 nov". Spanish whatever the phone's language, like the rest of the app.
    public var shortText: String { "\(day) \(Self.monthAbbreviations[month - 1])" }

    /// 0 = domingo … 6 = sábado.
    public var weekday: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
        return calendar.component(.weekday, from: noon) - 1
    }

    public var weekdayText: String { Self.weekdayNames[weekday] }

    /// "miércoles 25 nov".
    public var longText: String { "\(weekdayText) \(shortText)" }

    /// "16 – 22 nov", "30 nov – 6 dic".
    public func rangeText(to end: StoreDay) -> String {
        if end.month == month && end.year == year { return "\(day) – \(end.shortText)" }
        return "\(shortText) – \(end.shortText)"
    }

    /// "sep – oct" for a bill covering two months, "sep" for one.
    func monthsText(to end: StoreDay) -> String {
        let first = Self.monthAbbreviations[month - 1], last = Self.monthAbbreviations[end.month - 1]
        return first == last ? first : "\(first) – \(last)"
    }
}

public enum ExpenseFormat {
    /// "$8,500.00" (es_MX, MXN), straight from the Decimal.
    public static func money(_ amount: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "es_MX")
        formatter.currencyCode = "MXN"
        return formatter.string(from: amount as NSDecimalNumber) ?? "$\(amount)"
    }

    /// "35:01 h" for 2101 minutes.
    public static func hours(minutes: Int) -> String {
        String(format: "%d:%02d h", minutes / 60, minutes % 60)
    }
}

// MARK: - Por pagar header (S21 step 4)

public struct DueHeader: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        /// Show the list.
        case rows
        /// No recurring rules at all: the "Agrega tus gastos fijos" card.
        case addFixedExpenses
        /// Rules exist, but nothing is due in the window.
        case nothingDue
    }

    public let count: Int
    public let total: Decimal
    public let text: String?
    public let state: State

    public static func make(rows: [DueRow], hasRules: Bool) -> DueHeader {
        guard !rows.isEmpty else {
            return DueHeader(count: 0, total: 0, text: nil, state: hasRules ? .nothingDue : .addFixedExpenses)
        }
        let total = rows.reduce(Decimal(0)) { $0 + ($1.amount ?? 0) }
        let payrollMissing = rows.contains { $0.isPayrollUnavailable }
        let text = "\(rows.count) · \(ExpenseFormat.money(total))" + (payrollMissing ? " + nómina" : "")
        return DueHeader(count: rows.count, total: total, text: text, state: .rows)
    }

    /// The store's bills by due date, then the general ones by due date (D8); equal dates keep the API's order.
    public static func ordered(_ rows: [DueRow]) -> [DueRow] {
        // Swift's sort isn't guaranteed stable, so the API's position breaks ties.
        rows.enumerated()
            .sorted { a, b in
                if a.element.isGeneral != b.element.isGeneral { return !a.element.isGeneral }
                if a.element.dueDate != b.element.dueDate { return a.element.dueDate < b.element.dueDate }
                return a.offset < b.offset
            }
            .map(\.element)
    }
}
