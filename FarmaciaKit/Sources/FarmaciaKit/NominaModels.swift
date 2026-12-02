import Foundation

// MARK: - Nómina models (S24 step 1)
//
// The store clock for shift times (Square sends RFC3339 with the location's offset
// or in UTC; the screen always shows Mexico City time) and GET /labor/active-shifts.

public enum StoreClock {
    /// Every store runs on Mexico City time (ops business-date.ts); no daylight saving since 2022.
    public static let timeZone = TimeZone(identifier: "America/Mexico_City")!

    /// "8:00 a.m." in the store's clock, whatever the phone's zone.
    public static func time(_ date: Date) -> String { DisplayDate.time(date, timeZone: timeZone) }

    /// "2026-11-16T14:57:00-06:00": the store's offset, seconds 00 (ops PUT /labor/shifts/:id wants an offset).
    public static func rfc3339(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: minute(date))
    }

    /// The instant truncated to the whole minute.
    public static func minute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    public static func date(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    static func decodeInstant<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) throws -> Date {
        let text = try c.decode(String.self, forKey: key)
        guard let date = date(text) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "Not RFC3339: \(text)")
        }
        return date
    }
}

// MARK: GET /labor/active-shifts

/// Someone clocked in right now at one of our stores.
public struct ActiveShiftRecord: Decodable, Sendable, Equatable {
    public let teamMemberId: String
    /// nil when Square has no name for them.
    public let name: String?
    public let locationId: String
    public let startAt: Date

    public var displayName: String {
        let trimmed = name?.trimmingCharacters(in: .whitespaces) ?? ""
        return trimmed.isEmpty ? Self.unnamed : trimmed
    }

    static let unnamed = "Sin nombre en Square"

    private enum CodingKeys: String, CodingKey { case teamMemberId, name, locationId, startAt }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamMemberId = try c.decode(String.self, forKey: .teamMemberId)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        locationId = try c.decode(String.self, forKey: .locationId)
        startAt = try StoreClock.decodeInstant(c, .startAt)
    }

    public init(teamMemberId: String, name: String?, locationId: String, startAt: Date) {
        self.teamMemberId = teamMemberId
        self.name = name
        self.locationId = locationId
        self.startAt = startAt
    }
}

public struct ActiveShiftsEnvelope: Decodable, Sendable { public let data: [ActiveShiftRecord] }
