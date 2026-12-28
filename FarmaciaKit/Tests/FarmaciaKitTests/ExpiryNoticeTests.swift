import Foundation
import Testing
@testable import FarmaciaKit

struct ExpiryNoticeTests {
    // Noon UTC, so the expiry day is the same calendar day in any zone.
    private func day(_ offset: Int) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + Double(offset) * 86_400) }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let utc = TimeZone(identifier: "UTC")!

    private func lot(_ qty: Int, cost: String = "10", expiresIn days: Int?) -> BatchValuation {
        BatchValuation(batchId: "\(qty)-\(days ?? 0)", quantity: qty, unitCost: cost,
                       receivedAt: day(-30), expiryDate: days.map(day))
    }

    @Test func expiredLotsAreUnsellableAndCountedTogether() throws {
        let notice = try #require(ExpiryNotice.make(lots: [lot(3, cost: "20", expiresIn: -4), lot(2, cost: "10", expiresIn: -1), lot(9, expiresIn: 200)],
                                                    canViewCosts: true, now: now, timeZone: utc))
        #expect(notice.tone == .critical)
        #expect(notice.title == "5 uds no vendibles")
        #expect(notice.subtitle == "$80.00 a costo · vencieron este mes")
    }

    @Test func lotsExpiringWithinTheMonthWarn() throws {
        let notice = try #require(ExpiryNotice.make(lots: [lot(1, cost: "50", expiresIn: 12)], canViewCosts: true, now: now, timeZone: utc))
        #expect(notice.tone == .caution)
        #expect(notice.title == "1 ud por vencer")
        #expect(notice.subtitle == "$50.00 a costo · vence este mes")
    }

    @Test("given lots of different months, should say when the first one expired")
    func differentMonths() throws {
        let notice = try #require(ExpiryNotice.make(lots: [lot(3, expiresIn: -4), lot(2, expiresIn: -30)], canViewCosts: false, now: now, timeZone: utc))
        #expect(notice.subtitle == "el primer lote venció en diciembre")
    }

    @Test func expiredBeatsExpiringSoonAndFarOrEmptyLotsSayNothing() throws {
        let both = try #require(ExpiryNotice.make(lots: [lot(1, expiresIn: -2), lot(4, expiresIn: 5)], canViewCosts: true, now: now, timeZone: utc))
        #expect(both.title == "1 ud no vendible")
        #expect(ExpiryNotice.make(lots: [lot(4, expiresIn: 45), lot(2, expiresIn: nil), lot(0, expiresIn: -3)], canViewCosts: true, now: now, timeZone: utc) == nil)
    }

    @Test func aCashierSeesNoCost() throws {
        let notice = try #require(ExpiryNotice.make(lots: [lot(3, cost: "20", expiresIn: -4)], canViewCosts: false, now: now, timeZone: utc))
        #expect(!notice.subtitle.contains("$"))
        #expect(notice.subtitle == "vencieron este mes")
    }
}
