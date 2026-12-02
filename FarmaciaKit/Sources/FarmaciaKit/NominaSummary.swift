import Foundation

// MARK: - Nómina summary (S24 step 4, D2, D4, D5, D6)
//
// One person's shifts for the period as the screen shows them: the rows in scope,
// the total (the sum of those rows in cents, so every number on screen adds up),
// the store split in "Todas", the notes and which rows can be edited.

public struct NominaSummary: Equatable, Sendable {
    public struct Input: Sendable {
        public let shifts: [PayrollSummaryRecord.Shift]
        public let hourlyRate: Decimal
        /// The short name ("Jaquelín").
        public let name: String
        /// The person's payroll-config row; nil when there is none or the caller can't read it (manager).
        public let config: PayrollConfigRow?
        public let role: StaffRole
        public let scope: NominaScope
        public let sessionStoreId: String
        public let storeNames: [String: String]
        public let period: NominaPeriod
        public let today: StoreDay
        public let offline: Bool

        public init(shifts: [PayrollSummaryRecord.Shift], hourlyRate: Decimal, name: String, config: PayrollConfigRow?,
                    role: StaffRole, scope: NominaScope, sessionStoreId: String, storeNames: [String: String],
                    period: NominaPeriod, today: StoreDay, offline: Bool) {
            self.shifts = shifts
            self.hourlyRate = hourlyRate
            self.name = name
            self.config = config
            self.role = role
            self.scope = scope
            self.sessionStoreId = sessionStoreId
            self.storeNames = storeNames
            self.period = period
            self.today = today
            self.offline = offline
        }
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String { shift.id }
        public let shift: PayrollSummaryRecord.Shift
        /// "LUN"
        public let weekday: String
        /// "16"
        public let day: String
        /// "8:00 a.m. – 2:48 p.m.", "8:00 a.m. – en turno"
        public let range: String
        public let sub: String
        public let isOpen: Bool
        /// "6:48"
        public let duration: String
        /// "$170.00", or "—" for a fixed salary.
        public let cost: String
        public let canEdit: Bool
        public let accessibilityLabel: String
        public let storeName: String
    }

    public struct SplitLine: Equatable, Sendable {
        public let name: String
        public let amount: String
        public init(name: String, amount: String) {
            self.name = name
            self.amount = amount
        }
    }

    public let rows: [Row]
    public let caption: String
    /// nil when it can't be said in money (a fixed salary over a month or a range).
    public let total: Decimal?
    public let totalText: String
    public let growing: Bool
    public let facts: String
    public let split: [SplitLine]
    public let elsewhere: String?
    public let fixedNote: String?
    public let excludedNote: String?
    public let noRateNote: String?
    public let countText: String
    public let footer: String
    public let emptyText: String
    /// Whether a shift's cost is the person's pay (not a fixed salary, and Square has a rate): the sheet's "Pago del día".
    public let paysByHour: Bool

    /// The totals card: hidden when the period has no shifts in scope, unless the other-store note has something to say.
    public var showsTotals: Bool { !rows.isEmpty || elsewhere != nil }

    static let openFooter = "El turno abierto cuenta hasta ahora; el total cambia hasta que marque salida. "

    public static func make(_ input: Input) -> NominaSummary {
        let name = input.name
        let fixedAmount: Decimal? = {
            guard let c = input.config, c.included, c.mode == .fixed else { return nil }
            return c.fixedAmount
        }()
        let isFixed = fixedAmount != nil
        let isWeek = input.period.grain == .week
        let shown = input.shifts.filter { input.scope.includes($0.locationId) }.sorted { $0.startAt < $1.startAt }
        let others = input.shifts.filter { !input.scope.includes($0.locationId) }
        let storeName = { (s: PayrollSummaryRecord.Shift) -> String in
            s.locationId.flatMap { input.storeNames[$0] } ?? s.locationName ?? PayrollSummaryRecord.unknownStoreName
        }
        let canAdjust = !input.offline && (input.role == .owner || input.role == .manager)
        let home = input.config?.homeLocationId.flatMap { input.storeNames[$0] } ?? input.scope.storeId.flatMap { input.storeNames[$0] } ?? "su sucursal"

        let rows = shown.map { s -> Row in
            let editable = canAdjust && s.locationId != nil
                && (input.role == .owner || s.locationId == input.sessionStoreId)
            let end: String
            if let e = s.endAt {
                end = StoreClock.time(e) + ShiftEdit.laterDayText(s.day.days(until: StoreDay.today(now: e)))
            } else {
                end = "en turno"
            }
            let duration = Self.clock(s.workedMinutes)
            return Row(shift: s, weekday: Self.weekdayAbbreviations[s.day.weekday], day: String(s.day.day),
                       range: "\(StoreClock.time(s.startAt)) – \(end)",
                       sub: storeName(s) + " · " + (s.isOpen ? "En turno ahora · cuenta hasta que marque salida" : "Marcado en Square"),
                       isOpen: s.isOpen, duration: duration, cost: isFixed ? "—" : ExpenseFormat.money(s.cost),
                       canEdit: editable,
                       accessibilityLabel: "\(s.day.fullText), \(duration) horas" + (editable ? ", ajustar" : ""),
                       storeName: storeName(s))
        }

        let sum = shown.reduce(Decimal(0)) { $0 + $1.cost }
        let total: Decimal? = isFixed ? (isWeek ? fixedAmount : nil) : sum
        let minutes = shown.reduce(0) { $0 + $1.workedMinutes }
        let days = Set(shown.map(\.day)).count
        let storeCount = input.storeNames.count
        let allStores = storeCount == 2 ? "las dos sucursales" : "las \(storeCount) sucursales"
        let here = input.scope.storeId.flatMap { input.storeNames[$0] } ?? ""
        let excluded = input.config?.included == false
        let caption = isFixed ? (isWeek ? "Sueldo de la semana" : "Sueldo fijo")
            : excluded ? "Horas × tarifa"
            : input.scope == .all ? "Total a pagar · \(allStores)" : "Se carga a \(here)"
        let worked = Array(Set(shown.map(storeName))).sorted()
        let where_: String
        if input.scope != .all { where_ = "solo en \(here)" }
        else if worked.count == 1 { where_ = "solo en \(worked[0])" }
        else { where_ = worked.count == 2 ? "las dos sucursales" : "las \(worked.count) sucursales" }
        // A fixed salary over a month or a range says nothing about pay (Fredy 2026-12-01).
        let pay: String? = isFixed ? (isWeek ? "sueldo fijo" : nil) : "\(ExpenseFormat.money(input.hourlyRate)) por hora"
        let facts = ["\(days) \(days == 1 ? "día" : "días")", ExpenseFormat.hours(minutes: minutes), pay, where_]
            .compactMap { $0 }.joined(separator: " · ")

        var split: [SplitLine] = []
        if input.scope == .all, !isFixed {
            var order: [String?] = []
            for s in shown where !order.contains(s.locationId) { order.append(s.locationId) }
            if order.count > 1 {
                split = order.map { id in
                    let group = shown.filter { $0.locationId == id }
                    return SplitLine(name: "\(storeName(group[0])) · \(ExpenseFormat.hours(minutes: group.reduce(0) { $0 + $1.workedMinutes }))",
                                     amount: ExpenseFormat.money(group.reduce(Decimal(0)) { $0 + $1.cost }))
                }
            }
        }

        var elsewhere: String?
        if input.role == .owner, input.scope != .all, !others.isEmpty {
            let names = Array(Set(others.map(storeName))).sorted()
            let other = names.count == 1 ? names[0] : "otras sucursales"
            let n = others.count, turns = n == 1 ? "1 turno" : "\(n) turnos"
            let otherHours = ExpenseFormat.hours(minutes: others.reduce(0) { $0 + $1.workedMinutes })
            if isFixed {
                elsewhere = "\(name) también marcó \(turns) en \(other) (\(otherHours)). Con sueldo fijo no cambia nada: todo se carga a \(home)."
            } else {
                let money = ExpenseFormat.money(others.reduce(Decimal(0)) { $0 + $1.cost })
                let live = others.contains(where: \.isOpen) ? ", en turno ahora" : ""
                // Out of payroll: nothing is charged anywhere, so no "Eso se carga a …" (Fredy 2026-12-01).
                let charged = excluded ? "." : ". Eso se carga a \(other); velo en «Todas»."
                elsewhere = "\(name) también trabajó en \(other): \(turns), \(otherHours) (\(money))\(live)\(charged)"
            }
        }

        let fixedNote = fixedAmount.map {
            "\(name) tiene sueldo fijo de \(ExpenseFormat.money($0)) por semana (Recurrentes › Nómina). Sus turnos se ven aquí, pero no cambian el pago. Se carga a \(home), su sucursal."
        }
        let excludedNote = excluded
            ? "\(name) no entra en la nómina (Recurrentes › Nómina). Sus turnos se ven aquí, pero no se pagan por nómina." : nil
        let noRate = input.hourlyRate == 0 && !shown.isEmpty && !isFixed
        let noRateNote = noRate
            ? "\(name) no tiene tarifa por hora en Square, así que todo sale en $0. Ponla en Square › Personal › \(name) › Pago." : nil

        let anyOpen = shown.contains(where: \.isOpen)
        let footer: String
        if input.offline { footer = "Sin conexión: los turnos no se pueden ajustar." }
        else if !(input.role == .owner || input.role == .manager) { footer = "Solo el dueño o el encargado ajustan turnos." }
        else { footer = (anyOpen && !isFixed ? openFooter : "") + "Toca un turno para corregir la entrada o la salida." }

        let b = input.period.bounds(today: input.today)
        let from = b.lowerBound.month == b.upperBound.month && b.lowerBound.year == b.upperBound.year
            ? String(b.lowerBound.day) : b.lowerBound.shortText
        let emptyText = "\(name) no marcó entrada en Square entre el \(from) y el \(b.upperBound.shortText). Si trabajó, que marque en Square: desde aquí solo se ajustan turnos que ya existen."

        return NominaSummary(rows: rows, caption: caption, total: total,
                             totalText: total.map(ExpenseFormat.money) ?? "—", growing: anyOpen && !isFixed,
                             facts: facts, split: split, elsewhere: elsewhere, fixedNote: fixedNote,
                             excludedNote: excludedNote, noRateNote: noRateNote,
                             countText: rows.isEmpty ? "" : String(rows.count), footer: footer, emptyText: emptyText,
                             paysByHour: !isFixed && input.hourlyRate > 0)
    }

    static let weekdayAbbreviations = ["DOM", "LUN", "MAR", "MIÉ", "JUE", "VIE", "SÁB"]

    /// "6:48" for 408 minutes.
    static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }
}
