import Testing
@testable import FarmaciaKit

struct CostPencilTests {
    @Test func ownerAndManagerGetThePencil() {
        #expect(CostPencil.isVisible(isManagerOrOwner: true, tracksInventory: true))
    }

    @Test func nobodyElseDoes() {
        #expect(!CostPencil.isVisible(isManagerOrOwner: false, tracksInventory: true))
    }

    @Test func aProductWithoutStockHasNoMovimientosToGoTo() {
        #expect(!CostPencil.isVisible(isManagerOrOwner: true, tracksInventory: false))
        #expect(CostPencil.isVisible(isManagerOrOwner: true, tracksInventory: nil))
    }
}
