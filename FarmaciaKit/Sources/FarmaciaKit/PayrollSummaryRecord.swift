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

    private enum CodingKeys: String, CodingKey {
        case teamMemberId, period, hourlyRate, totalWorkedMinutes, totalCost, stores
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
    }
}

public struct PayrollSummaryEnvelope: Decodable, Sendable { public let data: PayrollSummaryRecord }

extension KeyedDecodingContainer {
    /// A JSON number as exact cents (1049.6 -> 1049.60, not 1049.6000000000001).
    fileprivate func decodeCents(forKey key: Key) throws -> Decimal {
        let value = try decode(Double.self, forKey: key)
        return Decimal(string: String(format: "%.2f", value), locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}
