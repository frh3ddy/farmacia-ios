import Foundation

// MARK: - Pay draft (S21 step 6)
//
// The pay sheet's state for one occurrence: what it shows, whether Pagar is
// enabled, and the request(s) to send to POST /expenses/upcoming/:id/pay.
// One draft per sheet opening: its `clientRequestId` is made once, so a retry
// after a timeout replays instead of booking twice.

/// The body of POST /expenses/upcoming/:id/pay (ops PayOccurrenceInput).
public struct PayRequest: Encodable, Equatable, Sendable {
    public struct Person: Encodable, Equatable, Sendable {
        public let teamMemberId: String
        /// What this person is paid, when the caller sets it (nil: the server's figure).
        public var amount: Decimal?

        public init(teamMemberId: String, amount: Decimal? = nil) {
            self.teamMemberId = teamMemberId
            self.amount = amount
        }
    }

    public var date: String
    /// VARIES bills only; FIXED sends nothing and the server uses the rule's amount.
    public var amount: Decimal?
    public var reference: String?
    public var clientRequestId: String
    /// Payroll only: the people checked.
    public var people: [Person]?
    public var includeOtherStores: Bool?
    /// Bills only, and only when the person changed them.
    public var periodStart: String?
    public var periodEnd: String?
}

public struct PayDraft: Sendable {
    public struct PersonRow: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let facts: String
        public let amountText: String
        public let isOn: Bool
        /// Show the "También ganó … en {otra}" switch.
        public let hasOther: Bool
        public let joined: Bool
        public let otherTitle: String
        public let otherHint: String
    }

    public var amountInput = ""
    public var reference = ""
    public private(set) var payDate: StoreDay
    public private(set) var periodFrom: StoreDay
    public private(set) var periodTo: StoreDay

    private let occurrence: UpcomingExpense
    private let rule: RecurringRule?
    private let storeName: String
    private let today: StoreDay
    private let canJoinOtherStores: Bool
    private let clientRequestId: String
    private var unchecked: Set<String> = []
    private var joinedIds: Set<String> = []

    public init(_ u: UpcomingExpense, rule: RecurringRule?, storeName: String, today: StoreDay, canJoinOtherStores: Bool,
                clientRequestId: String = UUID().uuidString) {
        occurrence = u
        self.rule = rule
        self.storeName = storeName
        self.today = today
        self.canJoinOtherStores = canJoinOtherStores
        self.clientRequestId = clientRequestId
        payDate = today
        periodFrom = u.periodStart
        periodTo = u.periodEnd
    }

    // MARK: Header

    public var occurrenceId: String { occurrence.id }
    /// The bill's own name ("Renta", "Nómina"), for the toast.
    public var occurrenceName: String { occurrence.name }

    public var isPayroll: Bool { occurrence.kind == .payroll }

    public var title: String {
        if isPayroll { return "Pagar nómina" }
        let first = occurrence.name.split(separator: " ").first.map(String.init) ?? occurrence.name
        return "Pagar \(first.lowercased())"
    }

    public var subtitle: String {
        if isPayroll {
            return "Nómina de \(storeName) · \(occurrence.periodStart.rangeText(to: occurrence.periodEnd)) · gasto de \(storeName)"
        }
        let scope = occurrence.locationId == nil ? "gasto general del negocio" : "gasto de \(storeName)"
        let late = occurrence.dueDate < today ? " · venció el \(occurrence.dueDate.shortText)" : ""
        return "\(occurrence.name) · \(scope)\(late)"
    }

    // MARK: Amount

    public var editsAmount: Bool { occurrence.kind == .varies }

    public var amountText: String { occurrence.amount.map(ExpenseFormat.money) ?? "" }

    public var amountNote: String {
        guard let estimate = occurrence.amount else { return "El monto cambia cada recibo. Escribe el del recibo." }
        return "El monto cambia cada recibo. Escribe el del recibo: el estimado (~\(Self.wholeMoney(estimate))) sale de los últimos 3 pagos."
    }

    /// What was typed, when it is a positive amount in whole cents ("$1,450.50" works).
    public var typedAmount: Decimal? {
        let text = amountInput.filter { $0 != "$" && $0 != "," && !$0.isWhitespace }
        guard text.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0 else { return nil }
        return value
    }

    // MARK: Date and reference

    public mutating func setPayDate(_ day: StoreDay) { payDate = min(day, today) }

    // MARK: Period (bills)

    public var isBill: Bool { !isPayroll && rule?.periodRule == .billMonths }

    private var periodIsDefault: Bool { periodFrom == occurrence.periodStart && periodTo == occurrence.periodEnd }
    private var periodIsValid: Bool { periodFrom <= periodTo }

    public mutating func setPeriod(from: StoreDay, to: StoreDay) {
        periodFrom = from
        periodTo = to
    }

    public mutating func useDefaultPeriod() {
        periodFrom = occurrence.periodStart
        periodTo = occurrence.periodEnd
    }

    public var periodToggleLabel: String { periodIsDefault ? "Cambiar a las del recibo" : "Usar el de siempre" }

    /// "Corresponde a": "Diciembre 2026", "Sep – Oct 2026".
    public var periodText: String {
        let start = occurrence.periodStart, end = occurrence.periodEnd
        let first = MonthYear.monthNames[start.month - 1]
        if start.month == end.month && start.year == end.year { return "\(first) \(start.year)" }
        let abbreviations = StoreDay.monthAbbreviations.map(\.capitalized)
        if start.year == end.year { return "\(abbreviations[start.month - 1]) – \(abbreviations[end.month - 1]) \(start.year)" }
        return "\(abbreviations[start.month - 1]) \(start.year) – \(abbreviations[end.month - 1]) \(end.year)"
    }

    public var periodHint: String {
        isBill ? billHint : monthHint
    }

    private var monthHint: String {
        let start = occurrence.periodStart
        let ahead = (start.year, start.month) > (payDate.year, payDate.month)
        return ahead ? "Se paga por adelantado: cuenta en \(MonthYear.monthNames[start.month - 1].lowercased())" : "El mes del servicio"
    }

    private var billHint: String {
        guard periodIsValid else { return "El fin del periodo no puede ser antes del inicio." }
        let base = typedAmount ?? occurrence.amount
        let shares = base.map { ExpenseShare.byMonth(type: occurrence.type, amount: $0, covering: periodFrom...periodTo) } ?? []
        let months = ExpenseShare.byMonth(type: occurrence.type, amount: 1_000_000, covering: periodFrom...periodTo)
            .map { MonthYear.monthNames[$0.month.month - 1].lowercased() }
        guard let base, !shares.isEmpty else { return "Se reparte igual entre \(Self.list(months))." }
        _ = base
        let amounts = shares.map(\.amount)
        let split = amounts.first == amounts.last ? "\(ExpenseFormat.money(amounts[0])) cada mes" : amounts.map(ExpenseFormat.money).joined(separator: " + ")
        var hint = "Se reparte igual entre \(Self.list(months)): \(split)" + (typedAmount == nil ? " con el estimado" : "") + "."
        let payMonth = MonthYear(year: payDate.year, month: payDate.month)
        if !periodIsDefault, months.count > 1, ExpenseShare.byMonth(type: occurrence.type, amount: 1_000_000, covering: periodFrom...periodTo).contains(where: { $0.month == payMonth }) {
            hint += " Una parte cuenta en \(MonthYear.monthNames[payDate.month - 1].lowercased())."
        } else if periodIsDefault {
            hint += " Pon las fechas que trae el recibo si no coinciden."
        }
        return hint
    }

    // MARK: Payroll

    /// Nothing is left to remind of once this is booked.
    public var settlesOccurrence: Bool { !isPayroll || (!people.isEmpty && people.allSatisfy(\.isOn)) }

    public var people: [PersonRow] {
        (occurrence.payroll ?? []).map { person in
            let others = person.otherStores
            let on = !unchecked.contains(person.teamMemberId)
            let offered = canJoinOtherStores && !others.isEmpty && person.mode != .fixed
            let joined = offered && joinedIds.contains(person.teamMemberId)
            let otherAmount = others.reduce(Decimal(0)) { $0 + $1.amount }
            let otherName = Self.storeNames(others)
            let facts: String
            if person.mode == .fixed {
                facts = "Sueldo fijo por semana · se carga a \(storeName)"
            } else {
                var text = ExpenseFormat.hours(minutes: person.minutes) + (others.isEmpty ? "" : " en \(storeName)")
                if let rate = person.rate { text += " · \(ExpenseFormat.money(rate)) por hora" }
                facts = text
            }
            return PersonRow(
                id: person.teamMemberId, name: person.name, facts: facts,
                amountText: ExpenseFormat.money(person.amount + (joined && on ? otherAmount : 0)),
                isOn: on, hasOther: offered && on, joined: joined,
                otherTitle: !offered ? "" : joined
                    ? "Incluye \(ExpenseFormat.money(otherAmount)) de \(otherName.full)"
                    : "También ganó \(ExpenseFormat.money(otherAmount)) en \(otherName.full) (\(ExpenseFormat.hours(minutes: others.reduce(0) { $0 + $1.minutes })))",
                otherHint: !offered ? "" : joined
                    ? "Se registra \(ExpenseFormat.money(person.amount)) en \(storeName) y \(ExpenseFormat.money(otherAmount)) en \(otherName.short), y ya no aparece en Por pagar de \(otherName.short)."
                    : "Actívalo para pagarle todo junto. Si no, \(otherName.short) lo paga desde su Por pagar.")
        }
    }

    public mutating func togglePerson(_ id: String) {
        if unchecked.contains(id) { unchecked.remove(id) } else { unchecked.insert(id) }
    }

    public mutating func toggleJoin(_ id: String) {
        guard canJoinOtherStores, let person = occurrence.payroll?.first(where: { $0.teamMemberId == id }),
              !person.otherStores.isEmpty, person.mode != .fixed else { return }
        if joinedIds.contains(id) { joinedIds.remove(id) } else { joinedIds.insert(id) }
    }

    /// "Revisar turnos" (S24): Nómina on the first person still checked (else the first) and the occurrence's week.
    public var reviewTarget: (memberId: String?, week: ClosedRange<StoreDay>) {
        let people = occurrence.payroll ?? []
        let person = people.first { !unchecked.contains($0.teamMemberId) } ?? people.first
        return (person?.teamMemberId, occurrence.periodStart...occurrence.periodEnd)
    }

    public var payrollNote: String {
        let s = occurrence.periodStart, e = occurrence.periodEnd
        let range = (s.month == e.month && s.year == e.year) ? "del \(s.day) al \(e.shortText)" : "del \(s.shortText) al \(e.shortText)"
        return "Por horas: turnos en \(storeName) \(range) × tarifa. Sueldo fijo: el monto acordado. Se registra un gasto por persona y por sucursal, pagado hoy."
    }

    private var checked: [PayrollPerson] { (occurrence.payroll ?? []).filter { !unchecked.contains($0.teamMemberId) } }

    private func isJoined(_ person: PayrollPerson) -> Bool {
        canJoinOtherStores && joinedIds.contains(person.teamMemberId) && !person.otherStores.isEmpty && person.mode != .fixed
    }

    // MARK: Button

    public var payLabel: String {
        if isPayroll {
            let on = checked
            guard !on.isEmpty else { return "Elige a quién pagas" }
            let other = on.filter(isJoined).reduce(Decimal(0)) { $0 + $1.otherStores.reduce(0) { $0 + $1.amount } }
            let total = on.reduce(Decimal(0)) { $0 + $1.amount } + other
            var label = "Pagar a \(on.count) · \(ExpenseFormat.money(total))"
            if other > 0 {
                let stores = on.filter(isJoined).flatMap(\.otherStores)
                label += " (incl. \(ExpenseFormat.money(other)) de \(Self.storeNames(stores).short))"
            }
            return label
        }
        if occurrence.kind == .varies {
            return typedAmount.map { "Marcar pagado · \(ExpenseFormat.money($0))" } ?? "Escribe el monto del recibo"
        }
        return occurrence.amount.map { "Marcar pagado · \(ExpenseFormat.money($0))" } ?? "Marcar pagado"
    }

    public var canPay: Bool {
        if isPayroll { return !checked.isEmpty }
        if isBill && !periodIsValid { return false }
        if occurrence.kind == .varies { return typedAmount != nil }
        return occurrence.amount != nil
    }

    // MARK: Request

    /// One request, or two for payroll when only some people are paid together with their other store
    /// (the API's `includeOtherStores` is per request). Each has its own `clientRequestId`, stable for the draft.
    public var requests: [PayRequest] {
        let date = payDate.string
        let note = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let ref = note.isEmpty ? nil : note

        guard isPayroll else {
            return [PayRequest(
                date: date, amount: occurrence.kind == .varies ? typedAmount : nil, reference: ref, clientRequestId: clientRequestId,
                periodStart: isBill && !periodIsDefault ? periodFrom.string : nil, periodEnd: isBill && !periodIsDefault ? periodTo.string : nil)]
        }
        let together = checked.filter(isJoined).map { PayRequest.Person(teamMemberId: $0.teamMemberId) }
        // Only someone with hours at another store is affected by the flag; the rest can ride in either request.
        let leftOut = checked.filter { !isJoined($0) && !$0.otherStores.isEmpty && $0.mode != .fixed }
        guard !together.isEmpty, !leftOut.isEmpty else {
            return [PayRequest(date: date, reference: ref, clientRequestId: clientRequestId,
                               people: checked.map { PayRequest.Person(teamMemberId: $0.teamMemberId) }, includeOtherStores: !together.isEmpty)]
        }
        let alone = checked.filter { !isJoined($0) }.map { PayRequest.Person(teamMemberId: $0.teamMemberId) }
        var result = [PayRequest(date: date, reference: ref, clientRequestId: "\(clientRequestId)-con-otras", people: together, includeOtherStores: true)]
        result.append(PayRequest(date: date, reference: ref, clientRequestId: "\(clientRequestId)-solo-aqui", people: alone, includeOtherStores: false))
        return result
    }

    // MARK: Helpers

    private static func wholeMoney(_ amount: Decimal) -> String {
        let text = ExpenseFormat.money(amount)
        return text.hasSuffix(".00") ? String(text.dropLast(3)) : text
    }

    private static func list(_ names: [String]) -> String {
        names.count > 1 ? names.dropLast().joined(separator: ", ") + " y " + names[names.count - 1] : names.first ?? ""
    }

    /// "Farmacia Lolita" and "Lolita"; with stores that differ, "otras sucursales" for both.
    private static func storeNames(_ stores: [PayrollPerson.OtherStore]) -> (full: String, short: String) {
        let names = Set(stores.compactMap(\.locationName))
        guard names.count == 1, let name = names.first else { return ("otras sucursales", "otras sucursales") }
        return (name, name.hasPrefix("Farmacia ") ? String(name.dropFirst("Farmacia ".count)) : name)
    }
}
