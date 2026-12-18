import Testing
@testable import FarmaciaKit

struct ExpiredProductsTests {
    private func lot(expired: Bool) -> RowLot {
        RowLot(quantity: 2, unitCost: nil, daysUntilExpiry: expired ? -3 : 20, isExpired: expired)
    }

    @Test func vencidosIsAStateOfItsOwnOverTheExpiringList() {
        #expect(ProductFilter.expired.boardTitle == "Vencidos")
        #expect(ProductFilter.expired.apiValue == "expiring")
        #expect(ProductFilter.expired.dotTone == .critical)
        #expect(ProductRowState.shown(for: .expired, active: []) == .vencidos)
    }

    @Test func vencidosLeadsTheStateListForEveryRole() {
        let owner = ProductFilter.stateList(canViewCosts: true, showsPaused: true, showsArchived: true)
        let cashier = ProductFilter.stateList(canViewCosts: false, showsPaused: false, showsArchived: false)
        #expect(owner.first == .expired)
        #expect(cashier.first == .expired)
    }

    @Test func idsAreTheProductsWithAnExpiredLot() {
        let lots = ["a": [lot(expired: false), lot(expired: true)], "b": [lot(expired: false)], "c": []]
        #expect(ExpiredProducts.ids(lots: lots) == ["a"])
    }

    @Test func narrowKeepsOnlyExpiredAndPreservesOrder() {
        #expect(ExpiredProducts.narrow(["z", "a", "b"], to: ["a", "z"]) == ["z", "a"])
    }
}
