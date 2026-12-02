import Foundation

// MARK: - Ajustar turno (S24 step 5, D7, D8)
//
// The shift sheet: entrada and salida as store-clock times on the shift's day (a
// salida earlier than the entrada is the next day), the "Marcó salida" switch on
// open shifts only (a closed shift is never reopened), the checks before Guardar,
// "Vas a cambiar", the PUT body with only the changed fields, and the delete copy.

/// PUT /labor/shifts/:id. Nil fields are left out (the server keeps them).
public struct ShiftUpdateBody: Encodable, Equatable, Sendable {
    public let startAt: String?
    public let endAt: String?

    public init(startAt: String?, endAt: String?) {
        self.startAt = startAt
        self.endAt = endAt
    }
}

public struct ShiftEdit: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public let label: String
        public let value: String
        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public let shift: PayrollSummaryRecord.Shift
    public let personName: String
    public let storeName: String
    /// False for a fixed salary or no Square rate: no "Pago del día".
    public let paysByHour: Bool
    public let now: Date

    private var entradaMinute: Int
    private var salidaMinute: Int?
    /// Days from the shift's day to the salida's. Kept from the shift (a closed shift may pass midnight or last more
    /// than a day) until the salida is picked; nil then: "earlier than the entrada = next day".
    private var salidaDays: Int?

    public init(shift: PayrollSummaryRecord.Shift, personName: String, storeName: String, paysByHour: Bool, now: Date) {
        self.shift = shift
        self.personName = personName
        self.storeName = storeName
        self.paysByHour = paysByHour
        self.now = StoreClock.minute(now)
        entradaMinute = Self.minuteOfDay(shift.startAt)
        salidaMinute = shift.endAt.map(Self.minuteOfDay)
        salidaDays = shift.endAt.map { shift.day.days(until: StoreDay.today(now: $0)) }
    }

    // MARK: Fields

    public var entrada: Date { Self.date(shift.day, entradaMinute) }

    /// nil while the person is still clocked in.
    public var salida: Date? {
        salidaMinute.map { Self.date(shift.day.adding(days: salidaOffset), $0) }
    }

    private var salidaOffset: Int {
        salidaDays ?? (salidaMinute.map { $0 < entradaMinute ? 1 : 0 } ?? 0)
    }

    public var hasSalida: Bool { salidaMinute != nil }
    public var salidaIsNextDay: Bool { hasSalida && salidaOffset > 0 }
    /// " +1 día", " +2 días", or "" on the entrada's day.
    public var salidaDayText: String { hasSalida ? Self.laterDayText(salidaOffset) : "" }
    /// The switch is only for an open shift: on adds the salida; a closed shift can't be reopened.
    public var showsSwitch: Bool { shift.isOpen }
    public var salidaHint: String { hasSalida ? "Apágalo si sigue trabajando" : "Sigue en turno: el tiempo cuenta hasta ahora" }

    /// The hour and minute of `picked` (store clock) on the shift's day.
    public mutating func setEntrada(_ picked: Date) { entradaMinute = Self.minuteOfDay(picked) }

    /// The hour and minute of `picked`. A closed shift puts it on the day closest to its original salida, among the days
    /// where it isn't before the entrada (a 25 h shift stays about 25 h; an overnight shift corrected to 11:30 p.m. ends
    /// the same day). A shift that was open reads a time earlier than the entrada as the next day.
    public mutating func setSalida(_ picked: Date) {
        let minute = Self.minuteOfDay(picked)
        salidaMinute = minute
        guard let original = shift.endAt else { salidaDays = nil; return }
        let span = shift.day.days(until: StoreDay.today(now: original))
        salidaDays = (0...max(span + 1, 1))
            // ≥, not >: a salida picked at the entrada's own time stays that day and shows the error, not +24 h.
            .filter { Self.date(shift.day.adding(days: $0), minute) >= entrada }
            .min { abs(Self.date(shift.day.adding(days: $0), minute).timeIntervalSince(original))
                < abs(Self.date(shift.day.adding(days: $1), minute).timeIntervalSince(original)) }
    }

    public mutating func setHasSalida(_ on: Bool) {
        guard showsSwitch else { return }
        salidaMinute = on ? Self.minuteOfDay(now) : nil
        salidaDays = on ? shift.day.days(until: StoreDay.today(now: now)) : nil
    }

    // MARK: Checks and diff

    public var error: String? {
        if let s = salida, s <= entrada { return "La salida debe ser después de la entrada." }
        if entrada > now || (salida.map { $0 > now } ?? false) { return "No puede ser después de ahora." }
        return nil
    }

    private var entradaChanged: Bool { entrada != StoreClock.minute(shift.startAt) }
    private var salidaChanged: Bool { salida != shift.endAt.map(StoreClock.minute) }

    public var isChanged: Bool { entradaChanged || salidaChanged }
    public var canSave: Bool { isChanged && error == nil }
    public var saveLabel: String { isChanged ? "Guardar cambios" : "Sin cambios" }

    public var body: ShiftUpdateBody? {
        guard isChanged else { return nil }
        return ShiftUpdateBody(startAt: entradaChanged ? StoreClock.rfc3339(entrada) : nil,
                               endAt: salidaChanged ? salida.map(StoreClock.rfc3339) : nil)
    }

    private var oldMinutes: Int { Self.minutes(StoreClock.minute(shift.startAt), shift.endAt.map(StoreClock.minute) ?? now) }
    private var newMinutes: Int { Self.minutes(entrada, salida ?? now) }

    public var diff: [Line] {
        var lines: [Line] = []
        if entradaChanged {
            lines.append(Line(label: "Entrada", value: "\(StoreClock.time(shift.startAt)) → \(StoreClock.time(entrada))"))
        }
        if salidaChanged {
            let old = shift.endAt.map(StoreClock.time) ?? "sin salida"
            let new = salida.map { StoreClock.time($0) + salidaDayText } ?? "sin salida"
            lines.append(Line(label: "Salida", value: "\(old) → \(new)"))
        }
        if oldMinutes != newMinutes {
            lines.append(Line(label: "Duración", value: "\(NominaSummary.clock(oldMinutes)) → \(NominaSummary.clock(newMinutes))"))
            if paysByHour {
                lines.append(Line(label: "Pago del día",
                                  value: "\(ExpenseFormat.money(pay(oldMinutes))) → \(ExpenseFormat.money(pay(newMinutes)))"))
            }
        }
        return lines
    }

    public var durationLabel: String { paysByHour ? "Duración · pago" : "Duración" }

    /// "6:48 · $170.00" when nothing changed.
    public var durationNow: String {
        NominaSummary.clock(oldMinutes) + (paysByHour ? " · \(ExpenseFormat.money(pay(oldMinutes)))" : "")
    }

    /// Minutes × rate, rounded to the cent half up like the server.
    private func pay(_ minutes: Int) -> Decimal {
        var raw = Decimal(minutes) * shift.hourlyRate / 60, rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .plain)
        return rounded
    }

    // MARK: Copy

    public var whoLine: String { "\(personName) · \(shift.day.fullText) · \(storeName)" }

    public func pastWeekNote(today: StoreDay) -> String? {
        NominaPeriod.isBeforeThisWeek(shift.day, today: today)
            ? "Si esta semana ya se pagó, el cambio no corrige el gasto: ajústalo en Gastos." : nil
    }

    public var deleteTitle: String { "¿Eliminar el turno del \(shift.day.fullText)?" }

    public var deleteText: String {
        "Se borra de Square y deja de contar en la nómina (\(durationNow)). Úsalo solo si marcó entrada por error. No se puede deshacer."
    }

    public var savedToast: String { "Turno del \(shift.day.fullText) guardado en Square" }
    public var deletedToast: String { "Turno del \(shift.day.fullText) eliminado" }

    // MARK: Store clock

    private static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = StoreClock.timeZone
        return cal
    }

    private static func minuteOfDay(_ date: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return c.hour! * 60 + c.minute!
    }

    private static func date(_ day: StoreDay, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day,
                                           hour: minute / 60, minute: minute % 60))!
    }

    /// " +1 día", " +2 días"; "" for the same day (as the board: "12:05 a.m. +1 día").
    static func laterDayText(_ days: Int) -> String {
        switch days {
        case ...0: ""
        case 1: " +1 día"
        default: " +\(days) días"
        }
    }

    private static func minutes(_ from: Date, _ to: Date) -> Int { max(0, Int(to.timeIntervalSince(from) / 60)) }
}
