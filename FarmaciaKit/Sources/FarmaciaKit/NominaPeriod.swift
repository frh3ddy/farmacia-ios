import Foundation

// MARK: - Nómina period (S24 step 2, D3)
//
// Semana (lunes a domingo, store clock), Mes, or a Rango. The request always sends
// startDate/endDate from here (never weekOffset), so the bar and the request agree.

public enum NominaPeriod: Equatable, Sendable {
    /// `offset` weeks before this one (0 = this week).
    case week(offset: Int)
    /// `offset` months before this one.
    case month(offset: Int)
    case custom(StoreDay, StoreDay)

    public enum Grain: Sendable, CaseIterable { case week, month, range }

    public var grain: Grain {
        switch self {
        case .week: .week
        case .month: .month
        case .custom: .range
        }
    }

    /// A range the person picked; nil when start > end or end is after today.
    public static func range(_ start: StoreDay, _ end: StoreDay, today: StoreDay) -> NominaPeriod? {
        start <= end && end <= today ? .custom(start, end) : nil
    }

    public func bounds(today: StoreDay) -> ClosedRange<StoreDay> {
        switch self {
        case .week(let offset):
            let monday = Self.monday(of: today).adding(days: -7 * offset)
            return monday...monday.adding(days: 6)
        case .month(let offset):
            var year = today.year, month = today.month - offset
            while month < 1 { month += 12; year -= 1 }
            let first = StoreDay(year: year, month: month, day: 1)
            return first...StoreDay(year: year, month: month, day: first.daysInMonth)
        case .custom(let start, let end):
            return start...end
        }
    }

    public func params(today: StoreDay) -> [String: String] {
        let b = bounds(today: today)
        return ["startDate": b.lowerBound.string, "endDate": b.upperBound.string]
    }

    /// "23 – 29 nov 2026", "Noviembre 2026", "28 dic 2026 – 3 ene 2027".
    public func label(today: StoreDay) -> String {
        let b = bounds(today: today)
        if case .month = self { return "\(MonthYear.monthNames[b.lowerBound.month - 1]) \(b.lowerBound.year)" }
        let (s, e) = (b.lowerBound, b.upperBound)
        if s.year != e.year { return "\(s.shortText) \(s.year) – \(e.shortText) \(e.year)" }
        return "\(s.rangeText(to: e)) \(e.year)"
    }

    public func sub(today: StoreDay) -> String {
        switch self {
        case .week(0): "Esta semana · lunes a domingo"
        case .week(1): "Semana pasada"
        case .week(let n): "Hace \(n) semanas"
        case .month(0): "Este mes · al \(today.weekdayText) \(today.day)"
        case .month: "Mes completo"
        case .custom: "Rango · toca para cambiar fechas"
        }
    }

    public var canGoNext: Bool {
        switch self {
        case .week(let n), .month(let n): n > 0
        case .custom: false
        }
    }

    public var previous: NominaPeriod {
        switch self {
        case .week(let n): .week(offset: n + 1)
        case .month(let n): .month(offset: n + 1)
        case .custom: self
        }
    }

    public var next: NominaPeriod {
        switch self {
        case .week(let n): .week(offset: max(0, n - 1))
        case .month(let n): .month(offset: max(0, n - 1))
        case .custom: self
        }
    }

    /// A day in a week that has already ended (D7: it may have been paid).
    public static func isBeforeThisWeek(_ day: StoreDay, today: StoreDay) -> Bool { day < monday(of: today) }

    static func monday(of day: StoreDay) -> StoreDay { day.adding(days: -((day.weekday + 6) % 7)) }
}

// MARK: - Where Nómina opens (Fredy 2026-12-02)

/// "Revisar turnos" in Por pagar opens on that person and week; from Más, on the first chip and this week.
public struct NominaStart: Equatable, Sendable {
    public let memberId: String?
    public let period: NominaPeriod

    public static func make(memberId: String?, week: ClosedRange<StoreDay>?, chips: [String], today: StoreDay) -> NominaStart {
        let member = memberId.flatMap { chips.contains($0) ? $0 : nil } ?? chips.first
        return NominaStart(memberId: member, period: week.map { NominaPeriod.containing($0, today: today) } ?? .week(offset: 0))
    }
}
