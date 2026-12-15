import Foundation

// MARK: - Recent receiving (Recibir)
//
// A product already received at this store today or yesterday: a warning at the
// top of Recibir, so a delivery isn't entered twice. From the server's history
// (GET /inventory/receive/product/:id), so it survives closing the scanner and
// covers a receiving made on another phone. A warning, not a block: a second
// lot of the same product is normal.

public enum RecentReceiving {
    public struct Row: Equatable, Sendable {
        public let receivedAt: Date
        public let quantity: Int
        public let locationId: String
        public let supplierName: String?

        public init(receivedAt: Date, quantity: Int, locationId: String, supplierName: String?) {
            self.receivedAt = receivedAt
            self.quantity = quantity
            self.locationId = locationId
            self.supplierName = supplierName
        }
    }

    /// `rows` newest first, as the API returns them; nil when they couldn't be loaded.
    public static func note(_ rows: [Row]?, locationId: String, now: Date = Date(), timeZone: TimeZone = .current) -> RepeatNote? {
        guard let rows else { return RepeatNote(title: "No se pudo revisar si ya se recibió hoy o ayer", detail: nil) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let since = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return nil }
        let recent = rows.filter { $0.locationId == locationId && $0.receivedAt >= since }
        guard let latest = recent.first else { return nil }
        let day = DisplayDate.relative(latest.receivedAt, now: now, timeZone: timeZone)
        let time = DisplayDate.time(latest.receivedAt, timeZone: timeZone)
        let check = "revisa que no sea la misma entrega"
        if recent.count == 1 {
            let verb = latest.quantity == 1 ? "recibió" : "recibieron"
            return RepeatNote(title: "Ya se \(verb) \(units(latest.quantity)) \(day)",
                              detail: ([latest.supplierName, time] as [String?]).compactMap { $0 }.joined(separator: " · ") + " · " + check)
        }
        let span = recent.allSatisfy { calendar.isDate($0.receivedAt, inSameDayAs: now) } ? "hoy" : "desde ayer"
        let total = units(recent.reduce(0) { $0 + $1.quantity })
        return RepeatNote(title: "Ya se recibió \(recent.count) veces \(span) · \(total)",
                          detail: (["última \(day)", latest.supplierName, time] as [String?]).compactMap { $0 }.joined(separator: " · ") + " · " + check)
    }
    private static func units(_ quantity: Int) -> String {
        quantity == 1 ? "1 ud" : "\(quantity) uds"
    }
}

/// A warning card on a form: a bold title and a quieter line under it (the Recibir board's "Ya se recibieron 19 uds ayer").
public struct RepeatNote: Equatable, Sendable {
    public let title: String
    public let detail: String?
    public init(title: String, detail: String?) {
        self.title = title
        self.detail = detail
    }
}
