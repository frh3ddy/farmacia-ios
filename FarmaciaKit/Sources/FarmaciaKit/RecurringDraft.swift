import Foundation

// MARK: - Recurrente editor (S23 step 3, D3, D4, D9, D10)
//
// The editor sheet's state: blank, from a quick pick, or from a saved rule.
// Guardar, the POST body, the PUT body with the changed fields only (null clears),
// pause, and the sheet's words (docs/design/boards/Recurrentes.dc.html).
// Owner and accountant only: the manager never opens it.

public struct RecurringDraft: Sendable {
    /// The empty state's quick picks (D9), in the board's order.
    public enum Template: CaseIterable, Sendable {
        case renta, luz, agua, internet, gas, nomina

        public var label: String {
            switch self {
            case .renta: "Renta"
            case .luz: "Luz (CFE)"
            case .agua: "Agua"
            case .internet: "Internet"
            case .gas: "Gas"
            case .nomina: "Nómina"
            }
        }
    }

    public struct Option<Value: Equatable & Sendable>: Equatable, Sendable {
        public let value: Value
        public let label: String
    }

    /// Recordatorio chips (D10). nil is Sin aviso.
    public static let reminderOptions: [Option<Int?>] = [
        .init(value: 0, label: "El mismo día"), .init(value: 1, label: "1 día antes"), .init(value: 3, label: "3 días antes"),
        .init(value: 7, label: "7 días antes"), .init(value: nil, label: "Sin aviso"),
    ]

    public static let frequencyOptions: [Option<RecurringFrequency>] = [
        .init(value: .weekly, label: "Semanal"), .init(value: .biweekly, label: "Quincenal"), .init(value: .monthly, label: "Mensual"),
        .init(value: .bimonthly, label: "Cada 2 meses"), .init(value: .yearly, label: "Anual"),
    ]

    public var name = ""
    public private(set) var type: ExpenseCategory?
    public var vendor = ""
    public var amountText = ""
    /// "General del negocio"; never for payroll.
    public var isGeneral = false {
        didSet { if isPayroll { isGeneral = false } }
    }
    public private(set) var kind: RecurringKind = .fixed
    public var schedule: RecurringSchedule
    public var periodRule: RecurringPeriodRule = .dueMonth
    public var remindDaysBefore: Int? = 3
    /// "Se cobra solo (domiciliado)": Siempre igual only.
    public var autoPaid = false {
        didSet { if kind != .fixed { autoPaid = false } }
    }
    public var isOffline = false

    public let original: RecurringRule?
    /// /upcoming's average of the last 3 payments, for Varía (D3).
    public let estimate: Decimal?
    /// Overdue occurrences of this rule in /upcoming (D2 warning).
    public let overdue: Int
    public let storeId: String
    public let storeName: String
    public let today: StoreDay
    public let storeHasPayroll: Bool

    /// "Nuevo": Siempre igual, Mensual on today's day, Aviso 3 días antes.
    public init(storeId: String, storeName: String, today: StoreDay, storeHasPayroll: Bool) {
        self.storeId = storeId
        self.storeName = storeName
        self.today = today
        self.storeHasPayroll = storeHasPayroll
        original = nil
        estimate = nil
        overdue = 0
        schedule = .new(today: today)
        isGeneral = storeId.isEmpty
    }

    /// A quick pick from the empty state; the amount is always left empty.
    public init(template: Template, storeId: String, storeName: String, today: StoreDay, storeHasPayroll: Bool) {
        self.init(storeId: storeId, storeName: storeName, today: today, storeHasPayroll: storeHasPayroll)
        name = template.label
        switch template {
        case .renta:
            type = .rent
            schedule.dayOfMonth = 1
        case .luz:
            type = .utilities
            kind = .varies
            vendor = "CFE"
            schedule.freq = .bimonthly
            periodRule = .billMonths
        case .agua, .internet:
            type = .utilities
        case .gas:
            type = .utilities
            kind = .varies
        case .nomina:
            setType(.payroll)
        }
    }

    /// Editing a saved rule.
    public init(rule: RecurringRule, estimate: Decimal?, overdue: Int, storeId: String, storeName: String, today: StoreDay,
                storeHasPayroll: Bool) {
        self.storeId = storeId
        self.storeName = storeName
        self.today = today
        self.storeHasPayroll = storeHasPayroll
        self.estimate = estimate
        self.overdue = overdue
        original = rule
        name = rule.name
        type = rule.type == .unknown ? nil : rule.type
        vendor = rule.vendor ?? ""
        kind = rule.kind == .unknown ? .fixed : rule.kind
        amountText = rule.amount.map { "\($0)" } ?? ""
        isGeneral = rule.locationId == nil
        schedule = RecurringSchedule(rule: rule, today: today)
        periodRule = rule.periodRule == .unknown ? .dueMonth : rule.periodRule
        remindDaysBefore = rule.remindDaysBefore
        autoPaid = rule.autoPaid
    }

    // MARK: Who and what

    public var isNew: Bool { original == nil }
    public var title: String { isNew ? "Nuevo recurrente" : "Editar recurrente" }
    public var isPayroll: Bool { kind == .payroll }
    public var isPaused: Bool { original?.paused ?? false }

    /// A saved payroll rule stays payroll, and a saved bill can't become one.
    public var canChangeKind: Bool { !isPayroll }
    public var canPickPayroll: Bool { isNew && !storeHasPayroll }
    public var payrollBlockedText: String? { isNew && storeHasPayroll ? "Ya hay una nómina en \(storeName)" : nil }
    /// "La nómina es de la sucursal donde se trabajó."
    public var canGeneral: Bool { !isPayroll }

    /// Tipo menu. Nómina switches to the payroll layout (D9); leaving it goes back to Siempre igual.
    public mutating func setType(_ new: ExpenseCategory) {
        if new == .payroll {
            guard canPickPayroll else { return }
            type = .payroll
            kind = .payroll
            isGeneral = false
            autoPaid = false
            vendor = ""
            periodRule = .dueMonth
            schedule.freq = .weekly
            schedule.weekday = 1
            remindDaysBefore = 0
            return
        }
        if isPayroll { kind = .fixed }
        type = new
    }

    /// Se repite chips. Into Cada 2 meses or Anual, "Próximo pago" starts on the day of the month already chosen,
    /// so the picker shows the date that is sent.
    public mutating func setFrequency(_ freq: RecurringFrequency) {
        let wasMonthStep = schedule.freq == .bimonthly || schedule.freq == .yearly
        schedule.freq = freq
        if (freq == .bimonthly || freq == .yearly) && !wasMonthStep { schedule.alignNextPayment(today: today) }
    }

    /// Siempre igual / Varía. Varía turns Se cobra solo off.
    public mutating func setKind(_ new: RecurringKind) {
        guard canChangeKind, new == .fixed || new == .varies else { return }
        kind = new
        if new != .fixed { autoPaid = false }
    }

    public var amount: Decimal? { ExpenseDraft.amount(from: amountText) }

    /// No session store: a store rule would send `locationId: ""` (an FK 500), so only "General" saves.
    public var hasStore: Bool { !storeId.isEmpty }

    public var saveHint: String? {
        hasStore || isGeneral ? nil : "Sin sucursal en esta sesión: solo puedes guardarlo como general del negocio."
    }

    public var canSave: Bool {
        guard !isOffline, hasStore || isGeneral, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, type != nil else { return false }
        return kind != .fixed || amount != nil
    }

    // MARK: Cada pago corresponde a

    public var periodOptions: [Option<RecurringPeriodRule>] {
        if schedule.isWeekly {
            return [.init(value: .dueMonth, label: "Al mes en que vence"), .init(value: .billMonths, label: "A los días desde el pago anterior")]
        }
        return [.init(value: .dueMonth, label: "Al mes en que vence"), .init(value: .previousMonth, label: "Al mes anterior"),
                .init(value: .billMonths, label: "A los meses del recibo")]
            + (spansMonths ? [.init(value: .billMonthsWithDue, label: "A los meses del recibo, con el del pago")] : [])
    }

    private var spansMonths: Bool { schedule.freq == .bimonthly || schedule.freq == .yearly }

    /// Al mes anterior is for monthly-and-longer only; con el del pago, for bills of several months.
    public var effectivePeriodRule: RecurringPeriodRule {
        (schedule.isWeekly && periodRule == .previousMonth) || (!spansMonths && periodRule == .billMonthsWithDue) ? .dueMonth : periodRule
    }

    /// An example with this bill's own next payment.
    public var periodHint: String {
        let rule = effectivePeriodRule
        if schedule.isWeekly {
            return rule == .billMonths
                ? "Ej.: lo que pagas el lunes 7 dic cuenta en los \(schedule.freq == .biweekly ? 14 : 7) días anteriores."
                : "Ej.: lo que pagas el 1 dic cuenta en diciembre."
        }
        let due = schedule.startDate(today: today), dueMonth = MonthYear(year: due.year, month: due.month)
        func name(_ offset: Int) -> String { MonthYear.monthNames[dueMonth.adding(months: offset).month - 1].lowercased() }
        guard rule == .previousMonth || rule.isBill else {
            return "Ej.: lo que vence el \(due.shortText) cuenta en \(name(0)), aunque lo pagues antes."
        }
        let last = rule == .billMonthsWithDue ? 0 : -1
        let months: String
        switch schedule.freq {
        case .bimonthly where rule.isBill: months = "\(name(last - 1)) y \(name(last))"
        case .yearly where rule.isBill: months = "los 12 meses de \(name(last - 11)) a \(name(last))"
        default: months = name(last)
        }
        return "Ej.: lo que pagas el \(due.shortText) cuenta en \(months)."
    }

    /// Changing an existing bill's rule leaves what's already recorded where it was.
    public var periodChangeNote: String? {
        guard let original, !isPayroll, effectivePeriodRule != original.periodRule else { return nil }
        return "Cambia los próximos pagos. Si uno ya registrado cuenta en otros meses, tócalo en Gastos para corregirlo."
    }

    // MARK: Words

    public var whoseHint: String {
        if isPayroll { return "La nómina es de la sucursal donde se trabajó." }
        return isGeneral ? "General: no es de una sucursal. Solo resta al total del negocio en Resultados, y aparece en Por pagar de las dos."
            : "Cuenta en lo que deja \(storeName)."
    }

    public var amountHint: String {
        kind == .varies ? "Varía cada recibo: al pagar escribes el real. El estimado no se escribe: sale de tus pagos."
            : "Al pagar puedes cambiarlo si ese mes fue distinto."
    }

    /// D3: Varía's amount is read only, from the last 3 payments.
    private var shownEstimate: Decimal? { original?.kind == .varies ? estimate : nil }
    public var estimateLabel: String {
        shownEstimate != nil ? "Estimado · de los últimos 3 recibos" : "Sin estimado: se calcula con los primeros pagos"
    }
    public var estimateText: String { shownEstimate.map { "~" + ExpenseFormat.money($0) } ?? "—" }

    public var autoHint: String {
        autoPaid ? "El día de cobro se registra como pagado solo. Te avisamos para que revises el estado de cuenta."
            : "Actívalo si el banco lo cobra solo: se registra pagado ese día."
    }

    public var nextLine: String {
        if isPaused { return "En pausa: sin próximo pago hasta que lo reanudes" }
        var text = "Próximo: " + schedule.nextLong(today: today)
        if isPayroll {
            let due = schedule.startDate(today: today)
            text += " (semana del \(Self.span(due.adding(days: -7), due.adding(days: -1))))"
        }
        return text
    }

    /// "16 al 22", "30 nov al 6 dic".
    static func span(_ a: StoreDay, _ b: StoreDay) -> String {
        a.month == b.month ? "\(a.day) al \(b.day)" : "\(a.shortText) al \(b.shortText)"
    }

    public var warning: String? {
        original.flatMap { schedule.warning(from: $0, overdue: overdue, today: today) }
    }

    // MARK: Pausar (D4)

    public var pauseLabel: String { isPaused ? "Reanudar" : "Pausar recurrente" }
    public var pauseLine: String {
        isPaused ? "En pausa: no aparece en Por pagar ni te avisa." : "No aparece en Por pagar ni te avisa hasta que lo reanudes."
    }
    public var pauseBody: RecurringRuleBody { ["paused": .flag(!isPaused)] }
    public var pauseToast: String {
        isPaused ? "Reanudado: vuelve a aparecer en Por pagar." : "En pausa. Sigue en la lista; reanúdalo cuando quieras."
    }

    // MARK: Toasts (D10: no promise about reminders until S25)

    public var saveToast: String { isNew ? "Listo: aparecerá en Gastos › Por pagar." : "Cambios guardados." }
    public static let deleteToast = "Recurrente eliminado. Los gastos que ya pagaste siguen en Gastos."

    // MARK: Push preview ("Así te llega el aviso")

    public var hasPreview: Bool { !isPaused && !name.isEmpty && (remindDaysBefore != nil || sendsAutoPaid) }

    public var pushWhen: String {
        if sendsAutoPaid { return "el día de cobro, 9:00 a.m." }
        let label = Self.reminderOptions.first { $0.value == remindDaysBefore }?.label ?? ""
        return label.lowercased() + ", 9:00 a.m."
    }

    public var pushTitle: String {
        if sendsAutoPaid { return PaymentReminders.chargeTitle(name) }
        return PaymentReminders.title(name, isPayroll: isPayroll, due: schedule.startDate(today: today), daysBefore: remindDaysBefore ?? 0)
    }

    /// Reads as `PaymentReminders` will send it. `people`: how many the "Por persona" estimate counts.
    public func pushBody(people: Int?, showsAmounts: Bool) -> String {
        let place = isGeneral && !isPayroll ? PaymentReminders.general : storeName
        if isPayroll {
            let due = schedule.startDate(today: today)
            return PaymentReminders.payrollBody(from: due.adding(days: -7), to: due.adding(days: -1), people: people, place: place)
        }
        let shown = kind == .varies ? shownEstimate : amount
        return PaymentReminders.billBody(amount: showsAmounts ? shown : nil, isEstimate: kind == .varies, vendor: vendor, place: place, isCharge: sendsAutoPaid)
    }

    // MARK: Create retry (POST /expenses/recurring has no clientRequestId)

    /// After a create timed out: the rule that appeared since (same name, kind and store), so the save counts as done
    /// instead of making a second one. nil: it didn't go through, retry.
    public func savedMatch(before: [RecurringRule], after: [RecurringRule]) -> RecurringRule? {
        let known = Set(before.map(\.id))
        let location = isGeneral ? nil : storeId
        return after.first { !known.contains($0.id) && $0.name == trimmedName && $0.kind == kind && $0.locationId == location }
    }

    /// Re-checked on fresh rules right before a payroll POST: one payroll rule per store.
    public func payrollConflict(in rules: [RecurringRule]) -> String? {
        guard isNew, isPayroll, rules.contains(where: { $0.kind == .payroll && $0.locationId == storeId }) else { return nil }
        return "Ya hay una nómina en \(storeName)"
    }

    // MARK: Bodies

    private var sendsAutoPaid: Bool { autoPaid && kind == .fixed }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedVendor: String { isPayroll ? "" : vendor.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var reminderFields: RecurringRuleBody {
        guard let remindDaysBefore else { return ["remindDaysBefore": .null] }
        return ["remindDaysBefore": .int(remindDaysBefore), "remindTime": .text("09:00")]
    }

    /// POST /expenses/recurring. The store is named: the API reads no locationId as general.
    public var createBody: RecurringRuleBody {
        var body: RecurringRuleBody = [
            "locationId": isGeneral ? .null : .text(storeId),
            "name": .text(trimmedName),
            "type": .text((type ?? .other).rawValue),
            "kind": .text(kind.rawValue),
            "periodRule": .text(effectivePeriodRule.rawValue),
            "autoPaid": .flag(sendsAutoPaid),
        ]
        if kind == .fixed, let amount { body["amount"] = .money(amount) }
        if !trimmedVendor.isEmpty { body["vendor"] = .text(trimmedVendor) }
        body.merge(schedule.fields(today: today)) { $1 }
        body.merge(reminderFields) { $1 }
        return body
    }

    /// PUT /expenses/recurring/:id: only what changed. startDate goes only with a schedule change (D2).
    public var updateBody: RecurringRuleBody {
        guard let rule = original else { return [:] }
        var body: RecurringRuleBody = [:]
        if trimmedName != rule.name { body["name"] = .text(trimmedName) }
        if let type, type != rule.type { body["type"] = .text(type.rawValue) }
        if trimmedVendor != (rule.vendor ?? "") { body["vendor"] = trimmedVendor.isEmpty ? .null : .text(trimmedVendor) }
        if kind != rule.kind { body["kind"] = .text(kind.rawValue) }
        if kind == .fixed, let amount, kind != rule.kind || amount != rule.amount { body["amount"] = .money(amount) }
        if sendsAutoPaid != rule.autoPaid { body["autoPaid"] = .flag(sendsAutoPaid) }
        if isGeneral != (rule.locationId == nil) { body["locationId"] = isGeneral ? .null : .text(storeId) }
        if schedule.changed(from: rule, today: today) { body.merge(schedule.fields(today: today)) { $1 } }
        if effectivePeriodRule != rule.periodRule { body["periodRule"] = .text(effectivePeriodRule.rawValue) }
        if remindDaysBefore != rule.remindDaysBefore { body.merge(reminderFields) { $1 } }
        return body
    }
}
