import Testing
@testable import FarmaciaKit

struct RecentFillTests {
    @Test func fetchesRecentsTheCacheDoesNotHoldYet() {
        #expect(RecentFill.idsToFetch(recent: ["a", "b", "c"], hasCost: ["b": false], withCosts: false) == ["a", "c"])
    }

    @Test func aRoleThatSeesCostsAlsoFetchesRowsWithoutOne() {
        #expect(RecentFill.idsToFetch(recent: ["a", "b", "c"], hasCost: ["a": true, "b": false], withCosts: true) == ["b", "c"])
    }
}
