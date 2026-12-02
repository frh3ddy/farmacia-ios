import Foundation

// GET /labor/payroll-summary (ops labor.service.ts PayrollSummary): { success, data }.
// Money here is a JSON number (not a string like /expenses), so it is rounded to cents on the way in.

public struct PayrollSummaryRecord: Decodable, Sendable {
    public struct Store: Decodable, Sendable {
        /// nil for hours at a Square location that isn't one of ours.
        public let locationId: String?
        public let locationName: String?
        public let workedMinutes: Int
        public let cost: Decimal

        private enum CodingKeys: String, CodingKey { case locationId, locationName, workedMinutes, cost }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            locationId = try c.decodeIfPresent(String.self, forKey: .locationId)
            locationName = try c.decodeIfPresent(String.self, forKey: .locationName)
            workedMinutes = try c.decodeIfPresent(Int.self, forKey: .workedMinutes) ?? 0
            cost = try c.decodeCents(forKey: .cost)
        }
    }

    public let teamMemberId: String
    public let periodStart: StoreDay
    public let periodEnd: StoreDay
    public let hourlyRate: Decimal
    public let totalWorkedMinutes: Int
    public let totalCost: Decimal
    public let stores: [Store]
    /// Every shift in the period (S24). A shift the app can't read (no start) is left out, not the whole summary.
    public let shifts: [Shift]

    private enum CodingKeys: String, CodingKey {
        case teamMemberId, period, hourlyRate, totalWorkedMinutes, totalCost, stores, shifts
    }
    private enum PeriodKeys: String, CodingKey { case startDate, endDate }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamMemberId = try c.decode(String.self, forKey: .teamMemberId)
        let p = try c.nestedContainer(keyedBy: PeriodKeys.self, forKey: .period)
        periodStart = try p.decode(StoreDay.self, forKey: .startDate)
        periodEnd = try p.decode(StoreDay.self, forKey: .endDate)
        hourlyRate = try c.decodeCents(forKey: .hourlyRate)
        totalWorkedMinutes = try c.decodeIfPresent(Int.self, forKey: .totalWorkedMinutes) ?? 0
        totalCost = try c.decodeCents(forKey: .totalCost)
        stores = try c.decodeIfPresent([Store].self, forKey: .stores) ?? []
        shifts = (try c.decodeIfPresent([Lossy<Shift>].self, forKey: .shifts) ?? []).compactMap(\.value)
    }
}

// MARK: - Shifts (S24 step 1)

extension PayrollSummaryRecord {
    /// One Square timecard as the API sends it (payroll-summary's `shifts[]` and the PUT /labor/shifts/:id answer).
    public struct Shift: Decodable, Sendable, Identifiable, Equatable {
        public let id: String
        /// The store day the shift started on.
        public let day: StoreDay
        public let startAt: Date
        /// nil while the person is still clocked in.
        public let endAt: Date?
        public let workedMinutes: Int
        public let hourlyRate: Decimal
        /// Minutes × rate, rounded to the cent by the server.
        public let cost: Decimal
        /// Our store; nil at a Square location that isn't ours, and in the PUT answer before ops O3.
        public let locationId: String?
        public let locationName: String?

        public var isOpen: Bool { endAt == nil }

        private enum CodingKeys: String, CodingKey {
            case shiftId, date, startAt, endAt, workedMinutes, hourlyRate, cost, locationId, locationName
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .shiftId)
            startAt = try StoreClock.decodeInstant(c, .startAt)
            endAt = try c.decodeIfPresent(String.self, forKey: .endAt) == nil ? nil : try StoreClock.decodeInstant(c, .endAt)
            day = try c.decodeIfPresent(StoreDay.self, forKey: .date) ?? StoreDay.today(now: startAt)
            workedMinutes = try c.decodeIfPresent(Int.self, forKey: .workedMinutes) ?? 0
            hourlyRate = try c.decodeIfPresent(Double.self, forKey: .hourlyRate) == nil ? 0 : try c.decodeCents(forKey: .hourlyRate)
            cost = try c.decodeIfPresent(Double.self, forKey: .cost) == nil ? 0 : try c.decodeCents(forKey: .cost)
            locationId = try c.decodeIfPresent(String.self, forKey: .locationId)
            locationName = try c.decodeIfPresent(String.self, forKey: .locationName)
        }

        public init(id: String, day: StoreDay, startAt: Date, endAt: Date?, workedMinutes: Int, hourlyRate: Decimal,
                    cost: Decimal, locationId: String?, locationName: String?) {
            self.id = id
            self.day = day
            self.startAt = startAt
            self.endAt = endAt
            self.workedMinutes = workedMinutes
            self.hourlyRate = hourlyRate
            self.cost = cost
            self.locationId = locationId
            self.locationName = locationName
        }
    }
}

/// PUT /labor/shifts/:id: `{ success, message, data: Shift }`.
public struct ShiftEnvelope: Decodable, Sendable { public let data: PayrollSummaryRecord.Shift }

/// Decodes an array element as nil instead of failing the whole array.
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

public struct PayrollSummaryEnvelope: Decodable, Sendable { public let data: PayrollSummaryRecord }

extension KeyedDecodingContainer {
    /// A JSON number as exact cents (1049.6 -> 1049.60, not 1049.6000000000001).
    fileprivate func decodeCents(forKey key: Key) throws -> Decimal {
        let value = try decode(Double.self, forKey: key)
        return Decimal(string: String(format: "%.2f", value), locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}
