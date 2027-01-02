import Foundation

// MARK: - Month view (S21 step 5)
//
// What the month card, chips and rows show, from GET /expenses (period overlap),
// the `scope=general` call and the unpaid occurrences. Each row's amount is its
// share of the month (ExpenseShare). "Falta pagar" follows the P&L's pendingExpenses
// (D7): unpaid expenses' share plus every unpaid occurrence overlapping the month.

public struct ExpenseMonth: Sendable {
    /// Whether Por pagar has arrived. Until it has, what's left to pay isn't known: not zero.
    public enum Bills: Sendable { case known, loading, failed }

    public enum Chip: CaseIterable, Sendable { case all, payroll, rent, utilities, other }

    public struct ChipCount: Equatable, Sendable {
        public let chip: Chip
        public let label: String
        public let count: Int
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let icon: String
        public let meta: String
        /// This month's share, not the whole expense.
        public let amount: Decimal
        public let amountText: String
        public let isPaid: Bool
        public let statusText: String
        public let isRecurring: Bool
        public let isGeneral: Bool
        /// Paid this month for a later one: listed, but not in this month's totals.
        public let isAhead: Bool
        /// Opens Editar gasto. A payroll row opens its payments instead (`payrollIds`).
        public var canEdit: Bool { chip != .payroll }
        public let chip: Chip
        /// The payments a payroll row adds up, one per person.
        public let payrollIds: [String]
        /// Those still owed: they can be marked paid together.
        public let owedPayrollIds: [String]
        let sortDate: Date
    }

    public let month: MonthYear
    public let rows: [Row]
    public let chips: [ChipCount]
    public let paidTotal: Decimal
    public let paidText: String
    public let paidCountText: String
    public let owedTotal: Decimal
    public let owedText: String
    public let owedCountText: String
    public let generalSentence: String?
    public let showsReportsLink: Bool
    public let canGoNext: Bool
    public let title: String
    public let shortName: String
    public let emptyText: String
    public let previous: MonthYear
    public let next: MonthYear

    public func rows(for chip: Chip) -> [Row] {
        chip == .all ? rows : rows.filter { $0.chip == chip }
    }

    public static func make(expenses: [ExpenseRecord], general: [ExpenseRecord], upcoming: [UpcomingExpense], payrollUnavailable: Bool, bills: Bills = .known,
                            month: MonthYear, today: StoreDay, storeName: String, canSeeGeneral: Bool) -> ExpenseMonth {
        let monthDays = month.days

        // Store expenses: in the month by share, or paid in it for a later month.
        var inMonth: [(record: ExpenseRecord, share: Decimal)] = []
        var ahead: [ExpenseRecord] = []
        for record in expenses where record.locationId != nil {
            let share = ExpenseShare.share(record, in: month)
            if share > 0 { inMonth.append((record, share)) }
            else if isAhead(record, of: monthDays) { ahead.append(record) }
        }

        var rows = groupedRows(inMonth, storeName: storeName, month: month)
        rows += ahead.map { plainRow($0, share: $0.amount, month: month, general: false, ahead: true) }
        var generalRows: [Row] = []
        if canSeeGeneral {
            for record in general {
                let share = ExpenseShare.share(record, in: month)
                if share > 0 { generalRows.append(plainRow(record, share: share, month: month, general: true, storeName: storeName)) }
            }
        }
        rows += generalRows
        rows = sorted(rows)

        let paidRows = rows.filter { $0.isPaid && !$0.isGeneral && !$0.isAhead }
        let paidTotal = inMonth.filter { $0.record.isPaid }.reduce(Decimal(0)) { $0 + $1.share }

        let owed = owedFigures(unpaidShares: inMonth.filter { !$0.record.isPaid }.map(\.share), unpaidRows: rows.filter { !$0.isPaid && !$0.isGeneral }.count,
                               upcoming: upcoming, month: month, unavailable: payrollUnavailable)

        let title = "\(MonthYear.monthNames[month.month - 1]) \(month.year)"
        let (sentence, link) = sentence(general: generalRows, ahead: ahead, storeName: storeName, canSeeGeneral: canSeeGeneral)

        let owedCaption = switch bills {
        case .known: owed.countText(monthName: MonthYear.monthNames[month.month - 1].lowercased(), today: today)
        case .loading: "Cargando…"
        case .failed: "No se pudo cargar"
        }

        return ExpenseMonth(
            month: month, rows: rows,
            chips: Chip.allCases.map { chip in
                ChipCount(chip: chip, label: label(chip), count: chip == .all ? rows.count : rows.filter { $0.chip == chip }.count)
            },
            paidTotal: paidTotal, paidText: ExpenseFormat.money(paidTotal), paidCountText: count(paidRows.count),
            owedTotal: owed.total, owedText: bills == .known ? (owed.approximate ? "~" : "") + ExpenseFormat.money(owed.total) : "—",
            owedCountText: owedCaption,
            generalSentence: sentence, showsReportsLink: link,
            canGoNext: month < MonthYear(year: today.year, month: today.month),
            title: title, shortName: MonthYear.monthNames[month.month - 1].lowercased(),
            emptyText: (rows.isEmpty ? "Aún no hay gastos en " : "No hay gastos de este tipo en ")
                + "\(MonthYear.monthNames[month.month - 1].lowercased()) de \(month.year).",
            previous: month.adding(months: -1), next: month.adding(months: 1))
    }

    // MARK: Rows

    private static func isAhead(_ record: ExpenseRecord, of month: ClosedRange<StoreDay>) -> Bool {
        guard record.isPaid, let date = record.date, let period = record.coveredDays else { return false }
        return month.contains(StoreDay.today(now: date)) && period.lowerBound > month.upperBound
    }

    private static func label(_ chip: Chip) -> String {
        switch chip {
        case .all: "Todos"
        case .payroll: "Nómina"
        case .rent: "Renta"
        case .utilities: "Servicios"
        case .other: "Otros"
        }
    }

    private static func chip(for type: ExpenseCategory) -> Chip {
        switch type {
        case .payroll: .payroll
        case .rent: .rent
        case .utilities: .utilities
        default: .other
        }
    }

    private static func count(_ n: Int) -> String { n == 1 ? "1 gasto" : "\(n) gastos" }

    /// Newest payment first; equal dates keep the API's order.
    private static func sorted(_ rows: [Row]) -> [Row] {
        rows.enumerated().sorted { a, b in
            a.element.sortDate != b.element.sortDate ? a.element.sortDate > b.element.sortDate : a.offset < b.offset
        }.map(\.element)
    }

    /// Payroll is one expense per person: one row per store and week. Everything else is its own row.
    private static func groupedRows(_ items: [(record: ExpenseRecord, share: Decimal)], storeName: String, month: MonthYear) -> [Row] {
        var rows: [Row] = []
        var groups: [String: [(record: ExpenseRecord, share: Decimal)]] = [:]
        var order: [String] = []
        for item in items {
            let r = item.record
            if r.type == .payroll, let start = r.periodStart, let end = r.periodEnd {
                let key = "\(r.locationId ?? "")|\(start.string)|\(end.string)"
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(item)
            } else {
                rows.append(plainRow(r, share: item.share, month: month, general: false))
            }
        }
        for key in order {
            if let group = groups[key] { rows.append(payrollRow(group, storeName: storeName, month: month)) }
        }
        return rows
    }

    private static func payrollRow(_ group: [(record: ExpenseRecord, share: Decimal)], storeName: String, month: MonthYear) -> Row {
        let first = group[0].record
        let period = first.coveredDays!
        let share = group.reduce(Decimal(0)) { $0 + $1.share }
        let whole = group.reduce(Decimal(0)) { $0 + $1.record.amount }
        let paid = group.allSatisfy { $0.record.isPaid }
        let latest = group.compactMap(\.record.date).max()
        let who = group.compactMap(\.record.createdByName).first
        let n = group.count

        // The board's partial row leads with the whole amount instead of the head count.
        var meta = [whole != share ? "De \(ExpenseFormat.money(whole))" : "\(n) \(n == 1 ? "persona" : "personas")"]
        if let latest { meta.append(StoreDay.today(now: latest).shortText) }
        if let who { meta.append(who) }
        if !paid { meta.append("por pagar") }
        if let days = daysNote(period, in: month) { meta.append(days) }
        return Row(
            id: "payroll|\(first.locationId ?? "")|\(period.lowerBound.string)", name: "Nómina de \(storeName) · \(period.lowerBound.rangeText(to: period.upperBound))",
            icon: ExpenseFormat.initials("Nómina"), meta: meta.joined(separator: " · "), amount: share, amountText: ExpenseFormat.money(share),
            isPaid: paid, statusText: paid ? "Pagado" : "Por pagar", isRecurring: group.contains { $0.record.recurringExpenseId != nil },
            isGeneral: false, isAhead: false, chip: .payroll, payrollIds: group.map(\.record.id), owedPayrollIds: group.filter { !$0.record.isPaid }.map(\.record.id),
            sortDate: latest ?? .distantPast)
    }

    /// "aquí cuenta 1 de sus 7 días" when only part of the week falls in the month.
    private static func daysNote(_ period: ClosedRange<StoreDay>, in month: MonthYear) -> String? {
        let total = period.lowerBound.days(until: period.upperBound) + 1
        let from = max(period.lowerBound, month.days.lowerBound), to = min(period.upperBound, month.days.upperBound)
        let inside = from <= to ? from.days(until: to) + 1 : 0
        return inside < total ? "aquí cuenta \(inside) de sus \(total) días" : nil
    }

    private static func plainRow(_ r: ExpenseRecord, share: Decimal, month: MonthYear, general: Bool, ahead: Bool = false, storeName: String = "") -> Row {
        let period = r.coveredDays
        let months = period.map { ExpenseShare.byMonth(type: r.type, amount: r.amount, covering: $0).count } ?? 1
        let multiMonth = r.type != .payroll && months > 1 && r.periodStart != nil
        var name = r.description ?? r.type.title
        if multiMonth, let period { name += " · recibo \(period.lowerBound.rangeText(to: period.upperBound))" }
        if general { name += " · general" }

        var meta: [String] = []
        if general { meta.append("Del negocio · no cuenta en \(storeName)") }
        else {
            if share != r.amount { meta.append("De \(ExpenseFormat.money(r.amount))") }
            if let vendor = r.vendor, !vendor.isEmpty { meta.append(vendor) }
        }
        if let date = r.date { meta.append(StoreDay.today(now: date).shortText) }
        if !general, let who = r.createdByName { meta.append(who) }
        if !r.isPaid { meta.append("por pagar") }
        if ahead, let period { meta.append("cuenta en \(monthsList(period, type: r.type, amount: r.amount))") }
        if !ahead, !general, r.type == .payroll, let period, let note = daysNote(period, in: month) { meta.append(note) }
        if !ahead, !general, multiMonth { meta.append("aquí cuenta 1 de sus \(months) meses") }

        return Row(
            id: r.id, name: name, icon: general ? "GE" : ExpenseFormat.initials(r.description ?? r.type.title), meta: meta.joined(separator: " · "),
            amount: share, amountText: ExpenseFormat.money(share), isPaid: r.isPaid, statusText: r.isPaid ? "Pagado" : "Por pagar",
            isRecurring: r.recurringExpenseId != nil, isGeneral: general, isAhead: ahead, chip: chip(for: r.type),
            payrollIds: r.type == .payroll ? [r.id] : [], owedPayrollIds: r.type == .payroll && !r.isPaid ? [r.id] : [], sortDate: r.date ?? .distantPast)
    }

    private static func monthsList(_ period: ClosedRange<StoreDay>, type: ExpenseCategory, amount: Decimal) -> String {
        let names = ExpenseShare.byMonth(type: type, amount: amount, covering: period).map { MonthYear.monthNames[$0.month.month - 1].lowercased() }
        return names.count > 1 ? names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1] : names.first ?? ""
    }

    // MARK: Falta pagar

    private struct Owed {
        var total: Decimal
        var rows: Int
        var approximate: Bool
        var payrollWithoutAmount: Bool
        /// Set when everything owed is due after the month.
        var firstLaterDue: StoreDay?

        func countText(monthName: String, today: StoreDay) -> String {
            if payrollWithoutAmount { return "\(ExpenseMonth.count(rows)) · nómina sin monto" }
            guard let due = firstLaterDue else { return "\(ExpenseMonth.count(rows)) de \(monthName)" }
            let when = due == today ? "vence hoy" : "\(due < today ? "venció" : "vence") el \(due.shortText)"
            return "\(ExpenseMonth.count(rows)) · \(rows == 1 ? "" : "el primero ")\(when)"
        }
    }

    private static func owedFigures(unpaidShares: [Decimal], unpaidRows: Int, upcoming: [UpcomingExpense], month: MonthYear, unavailable: Bool) -> Owed {
        var owed = Owed(total: unpaidShares.reduce(0, +), rows: unpaidRows, approximate: false, payrollWithoutAmount: false)
        var dues: [StoreDay] = []
        for u in upcoming where u.locationId != nil && u.periodStart <= month.days.upperBound && u.periodEnd >= month.days.lowerBound {
            owed.rows += 1
            dues.append(u.dueDate)
            if u.kind == .payroll && unavailable { owed.payrollWithoutAmount = true; continue }
            guard let amount = u.amount else { continue }
            owed.total += ExpenseShare.share(type: u.type, amount: amount, covering: u.periodStart...u.periodEnd, in: month)
            if u.amountIsEstimate || u.kind == .varies { owed.approximate = true }
        }
        if unpaidRows == 0, let first = dues.min(), first > month.days.upperBound { owed.firstLaterDue = first }
        return owed
    }

    // MARK: Sentence

    private static func sentence(general: [Row], ahead: [ExpenseRecord], storeName: String, canSeeGeneral: Bool) -> (String?, Bool) {
        var parts: [String] = []
        if !general.isEmpty {
            let sum = general.reduce(Decimal(0)) { $0 + $1.amount }
            parts.append("Aparte: \(ExpenseFormat.money(sum)) en gastos generales del negocio (no cuentan en lo que deja \(storeName)).")
        }
        if !ahead.isEmpty {
            let sum = ahead.reduce(Decimal(0)) { $0 + $1.amount }
            let months = Array(Set(ahead.compactMap { r in r.coveredDays.map { monthsList($0, type: r.type, amount: r.amount) } })).sorted().joined(separator: " y ")
            parts.append("Pagado por adelantado: \(ExpenseFormat.money(sum)) que cuentan en \(months).")
        }
        guard !parts.isEmpty else { return (nil, false) }
        if canSeeGeneral { parts.append("Se ven en Reportes › Resultados.") }
        return (parts.joined(separator: " "), canSeeGeneral)
    }
}

extension ExpenseFormat {
    /// "NÓ" for "Nómina de Oriente": the first two letters, for the round icon.
    public static func initials(_ name: String) -> String {
        String(name.filter(\.isLetter).prefix(2)).uppercased()
    }
}

extension ExpenseCategory {
    /// The type's name in Spanish, for a row with no description.
    public var title: String {
        switch self {
        case .rent: "Renta"
        case .utilities: "Servicios"
        case .payroll: "Nómina"
        case .insurance: "Seguro"
        case .supplies: "Insumos"
        case .marketing: "Publicidad"
        case .maintenance: "Mantenimiento"
        case .taxes: "Impuestos"
        case .bankFees: "Comisiones bancarias"
        case .software: "Software"
        case .professional: "Servicios profesionales"
        case .other, .unknown: "Otro"
        }
    }
}

extension MonthYear {
    func adding(months: Int) -> MonthYear {
        let index = year * 12 + (month - 1) + months
        return MonthYear(year: index / 12, month: index % 12 + 1)
    }

    static func < (a: MonthYear, b: MonthYear) -> Bool { (a.year, a.month) < (b.year, b.month) }
}
