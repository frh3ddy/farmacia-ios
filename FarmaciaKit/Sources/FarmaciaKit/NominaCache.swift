import Foundation

// MARK: - Nómina errors and the session cache (S24 step 6, D10, D11)

/// Labor errors carry no `code`, so they're read by status (never by message text).
public enum NominaError {
    public enum Action: Sendable { case load, save, delete }

    public static func text(_ error: Error, action: Action) -> String {
        guard let network = error as? NetworkError else { return fallback(action) }
        switch network {
        case .httpError(_, let message):
            // 400 and 404 on these routes are Spanish (ops O2 adds more 400s).
            return message.flatMap { $0.isEmpty ? nil : $0 } ?? fallback(action)
        case .unauthorized(let message):
            // A 403 here is the store check (ops O1) or the role at that store (ops #20); its reason is Spanish.
            return message ?? "No tienes acceso a esta sucursal."
        case .serverError(let message):
            // Shift writes answer 502s in Spanish since ops 469c9df; loads still send English 502s.
            guard action != .load, !message.isEmpty else { return squareDown(action) }
            return message
        default:
            return network.errorDescription ?? fallback(action)
        }
    }

    /// A load given up on purpose (the store changed, the screen closed): show nothing.
    public static func isCancelled(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if case .cancelled? = error as? NetworkError { return true }
        return false
    }

    public static func isOffline(_ error: Error) -> Bool {
        switch error as? NetworkError {
        case .networkUnavailable?, .timeout?: true
        default: false
        }
    }

    private static func squareDown(_ action: Action) -> String {
        switch action {
        case .load: "Square no respondió. Intenta de nuevo en un momento."
        case .save: "Square no aceptó el cambio; no se cambió nada. Intenta de nuevo."
        case .delete: "Square no borró el turno. Intenta de nuevo."
        }
    }

    private static func fallback(_ action: Action) -> String {
        switch action {
        case .load: "No se pudo cargar de Square."
        case .save: "No se pudo guardar el turno."
        case .delete: "No se pudo eliminar el turno."
        }
    }
}

/// What this session already loaded, for "Sin conexión · lo guardado" (D10). Memory only: wages never go to disk.
/// A new session key (another employee or store, or after a lock) empties it.
public struct NominaCache: Sendable {
    public struct Saved<Value: Sendable>: Sendable {
        public let value: Value
        public let savedAt: Date
    }

    public struct Team: Sendable {
        public let members: [TeamMemberRecord]
        public let config: [PayrollConfigRow]
        public let savedAt: Date
    }

    private struct Key: Hashable {
        let member: String
        /// The `locationId` sent; nil for the owner's all-stores call.
        let scope: String?
        let start: StoreDay
        let end: StoreDay
    }

    public private(set) var session: String
    public private(set) var team: Team?
    private var summaries: [Key: Saved<PayrollSummaryRecord>] = [:]

    public init(session: String) { self.session = session }

    public mutating func reset(session: String) {
        guard session != self.session else { return }
        self = NominaCache(session: session)
    }

    /// `session` is the one the call was made in: an answer that lands after a lock or a store switch is dropped.
    public mutating func storeTeam(members: [TeamMemberRecord], config: [PayrollConfigRow], at: Date, session: String) {
        guard session == self.session else { return }
        team = Team(members: members, config: config, savedAt: at)
    }

    public mutating func store(_ record: PayrollSummaryRecord, member: String, scope: String?,
                               period: ClosedRange<StoreDay>, at: Date, session: String) {
        guard session == self.session else { return }
        summaries[Key(member: member, scope: scope, start: period.lowerBound, end: period.upperBound)] =
            Saved(value: record, savedAt: at)
    }

    public func summary(member: String, scope: String?, period: ClosedRange<StoreDay>) -> Saved<PayrollSummaryRecord>? {
        summaries[Key(member: member, scope: scope, start: period.lowerBound, end: period.upperBound)]
    }

    /// The person's most recent saved period (by its last day).
    public func latestSaved(member: String, scope: String?) -> ClosedRange<StoreDay>? {
        summaries.keys.filter { $0.member == member && $0.scope == scope }
            .max { ($0.end, $0.start) < ($1.end, $1.start) }
            .map { $0.start...$0.end }
    }

    /// "Ver lo guardado: 16 – 22 nov"
    public static func savedLabel(_ period: ClosedRange<StoreDay>) -> String {
        "Ver lo guardado: \(period.lowerBound.rangeText(to: period.upperBound))"
    }

    /// "Guardado hoy a las 9:15 a.m. Pudo cambiar en Square desde entonces. Para ajustar turnos necesitas conexión."
    public static func staleText(savedAt: Date, now: Date) -> String {
        let day = StoreDay.today(now: savedAt)
        let when = day == StoreDay.today(now: now) ? "hoy" : "el \(day.shortText)"
        // "a.m." already ends the sentence.
        return "Guardado \(when) a las \(StoreClock.time(savedAt)) Pudo cambiar en Square desde entonces. Para ajustar turnos necesitas conexión."
    }
}

extension NominaPeriod {
    /// The period whose bounds these are today: a week or month by its offset, else a range.
    public static func containing(_ bounds: ClosedRange<StoreDay>, today: StoreDay) -> NominaPeriod {
        let (s, e) = (bounds.lowerBound, bounds.upperBound)
        if monday(of: s) == s, s.adding(days: 6) == e {
            return .week(offset: s.days(until: monday(of: today)) / 7)
        }
        if s.day == 1, e == StoreDay(year: s.year, month: s.month, day: s.daysInMonth) {
            return .month(offset: (today.year - s.year) * 12 + today.month - s.month)
        }
        return .custom(s, e)
    }
}
