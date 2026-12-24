import Foundation

// MARK: - Expiry notice (the detail's banner above the economics)
//
// The board's "5 uds no vendibles · $80.00 a costo · venció al cierre del 15 nov 2026" / "caducan 3 uds · … · al
// cierre del …" with a "Ver lotes" link. Expired lots (from the start of the expiry day, as `Expiry.tone`) win over
// the ones expiring within the month; the units and the cost at risk are summed over that group, and the date is
// the earliest expiry in it. Lots with no stock or no expiry say nothing. Cost only with `canViewCosts`.

public struct ExpiryNotice: Equatable, Sendable {
    public let tone: Tone
    public let title: String
    public let subtitle: String

    public static let soonDays = 30

    public static func make(lots: [BatchValuation], canViewCosts: Bool, now: Date = Date(),
                            timeZone: TimeZone = .current) -> ExpiryNotice? {
        let dated: [(lot: BatchValuation, days: Int)] = lots.compactMap { lot in
            guard lot.quantity > 0, let expiry = lot.expiryDate else { return nil }
            return (lot, Expiry.daysUntil(expiry, now: now, timeZone: timeZone))
        }
        let expired = dated.filter { $0.days <= 0 }
        let group = expired.isEmpty ? dated.filter { $0.days <= soonDays } : expired
        guard let earliest = group.min(by: { $0.days < $1.days })?.lot.expiryDate else { return nil }

        let units = group.reduce(0) { $0 + $1.lot.quantity }
        let unit = units == 1 ? "ud" : "uds"
        let isExpired = !expired.isEmpty
        let title = isExpired ? "\(units) \(unit) no vendible\(units == 1 ? "" : "s")" : "caducan \(units) \(unit)"
        let when = (isExpired ? "venció al cierre del " : "al cierre del ") + Expiry.display(earliest)
        var parts: [String] = []
        if canViewCosts {
            let risk = group.reduce(0.0) { $0 + Double($1.lot.quantity) * (Double($1.lot.unitCost) ?? 0) }
            parts.append("\(ReportFormat.currency(risk)) a costo")
        }
        parts.append(when)
        return ExpiryNotice(tone: isExpired ? .critical : .caution, title: title, subtitle: parts.joined(separator: " · "))
    }
}
