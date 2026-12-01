import Foundation

// MARK: - Expense draft (S22 step 1)
//
// The "Nuevo gasto" sheet's state: what the bottom bar says, whether Guardar is
// enabled, and which options this role sees. One draft per sheet opening: its
// `clientRequestId` is made once so a retry replays instead of booking twice.
// Today is injected; the store clock is Mexico City (StoreDay).

public struct ExpenseDraft: Sendable {
    public struct Chip: Equatable, Sendable {
        public let type: ExpenseCategory
        public let label: String
    }

    /// The type chips in the board's order and copy.
    public static let chips: [Chip] = [
        Chip(type: .payroll, label: "Nómina"), Chip(type: .rent, label: "Renta"),
        Chip(type: .utilities, label: "Luz, agua, internet"), Chip(type: .supplies, label: "Insumos"),
        Chip(type: .maintenance, label: "Mantenimiento"), Chip(type: .taxes, label: "Impuestos"),
        Chip(type: .insurance, label: "Seguro"), Chip(type: .marketing, label: "Publicidad"),
        Chip(type: .software, label: "Software"), Chip(type: .bankFees, label: "Comisiones"),
        Chip(type: .professional, label: "Contador o abogado"), Chip(type: .other, label: "Otro"),
    ]

    public var type: ExpenseCategory?
    public var amountText = ""
    /// The "General del negocio" switch; ignored when the role or the type can't use it.
    public var isGeneral = false
    public var isPaid = true
    public var isOffline = false
    public var what = ""
    public var vendor = ""
    public var reference = ""
    public var notes = ""
    /// "Corresponde a": nil means the month of the date.
    public var countsIn: MonthYear?
    /// What the type's last paid expense was (D7); set with `applyLast`.
    public internal(set) var last: LastExpenseInput?
    /// "Se repite" (owner, accountant, not payroll).
    public var repeats = false
    public var repeatFreq: RecurringFrequency = .monthly
    /// Day of the month for Mensual, Cada 2 meses and Anual; nil means the date's day.
    public var repeatDay: Int?
    /// 0 = domingo … 6, for Semanal and Quincenal; nil means the date's weekday.
    public var repeatWeekday: Int?
    /// "Aviso": 0, 1, 3 or 7 days before; nil is Sin aviso.
    public var remindDaysBefore: Int? = 3
    /// Payroll only: the week being paid (Monday to Sunday).
    public var payrollWeek: ClosedRange<StoreDay>?

    public private(set) var paidDate: StoreDay
    public var dueDate: StoreDay

    public let role: StaffRole
    public let storeName: String
    /// The session store: a "Se repite" rule must name it (POST /expenses/recurring reads no locationId as general).
    public var storeId: String?
    public let today: StoreDay
    public let clientRequestId: String

    public init(role: StaffRole, storeName: String, today: StoreDay, clientRequestId: String = UUID().uuidString) {
        self.role = role
        self.storeName = storeName
        self.today = today
        self.clientRequestId = clientRequestId
        paidDate = today
        dueDate = today.adding(days: 7)
    }

    public mutating func setPaidDate(_ day: StoreDay) { paidDate = min(day, today) }

    // MARK: Who sees what

    private var isOwnerOrAccountant: Bool { role == .owner || role == .accountant }

    /// Payroll is always the store where the work was done.
    public var canGeneral: Bool { isOwnerOrAccountant && type != .payroll }
    /// No session store: a store rule would POST `locationId: ""` (an FK 500), so only a general one repeats.
    public var canRepeat: Bool { isOwnerOrAccountant && type != .payroll && (isEffectivelyGeneral || storeId?.isEmpty == false) }
    public var isEffectivelyGeneral: Bool { isGeneral && canGeneral }

    // MARK: Amount

    /// The typed amount when it is positive and in whole cents ("$1,250.5" works).
    public var amount: Decimal? { Self.amount(from: amountText) }

    /// A typed amount when it is positive and in whole cents ("$1,250.5" works).
    public static func amount(from typed: String) -> Decimal? {
        let text = typed.filter { $0 != "$" && $0 != "," && !$0.isWhitespace }
        guard text.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0 else { return nil }
        return value
    }

    // MARK: Bottom bar

    /// The day the expense is dated: the payment, or the due day.
    public var date: StoreDay { isPaid ? paidDate : dueDate }

    public var canSave: Bool { type != nil && amount != nil }

    public var saveLabel: String {
        guard canSave else { return "Guardar" }
        if isOffline { return "Guardar en el teléfono" }
        return isPaid ? "Guardar gasto pagado" : "Guardar por pagar"
    }

    public var summary: String {
        guard let type else { return "Elige el tipo" }
        guard let amount else { return "Escribe el monto" }
        var parts = [Self.chipLabel(type), ExpenseFormat.money(amount)]
        if isPaid { parts.append(paidDate == today ? "pagado hoy" : "pagado el \(paidDate.shortText)") }
        else { parts.append("por pagar"); parts.append("vence \(dueDate.shortText)") }
        parts.append("cuenta en \(MonthYear.monthNames[countedMonth.month - 1].lowercased())")
        parts.append(isEffectivelyGeneral ? "general del negocio" : storeName)
        return parts.joined(separator: " · ")
    }

    // MARK: Month (D5)

    private var dateMonth: MonthYear { MonthYear(year: date.year, month: date.month) }

    /// The month the expense counts in.
    public var countedMonth: MonthYear { countsIn ?? dateMonth }

    /// The menu: the date's month, the 3 before and the 2 after.
    public var monthOptions: [MonthYear] { (-3...2).map { dateMonth.adding(months: $0) } }

    /// Payroll counts in its week, so the month isn't chosen.
    public var monthIsReadOnly: Bool { type == .payroll && payrollWeek != nil }

    /// What to send as periodStart/periodEnd: the week, a whole other month, or nothing.
    public var period: (start: StoreDay, end: StoreDay)? {
        if monthIsReadOnly, let week = payrollWeek { return (week.lowerBound, week.upperBound) }
        guard let month = countsIn, month != dateMonth else { return nil }
        return (month.days.lowerBound, month.days.upperBound)
    }

    public var monthHint: String {
        if monthIsReadOnly, let week = payrollWeek { return "La semana \(week.lowerBound.rangeText(to: week.upperBound))" }
        guard let month = countsIn, month != dateMonth else { return "El mes en el que se usó o se consumió" }
        let counts = MonthYear.monthNames[month.month - 1].lowercased()
        if dateMonth < month {
            return "Pagado antes: cuenta en \(counts), no en \(MonthYear.monthNames[dateMonth.month - 1].lowercased())"
        }
        return "Pagado tarde: cuenta en el mes que se usó"
    }

    private static func chipLabel(_ type: ExpenseCategory) -> String {
        chips.first { $0.type == type }?.label ?? type.title
    }
}
