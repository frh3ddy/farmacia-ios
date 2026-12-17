import Testing
@testable import FarmaciaKit

// Which state a row shows with no chip, its left rail, and the branch stock line (board `Productos.dc.html`).
struct ProductRowStateTests {
    @Test func expiredBeatsOutOfStock() {
        let s = ProductRowState.top(active: [.sinExistencia, .vencidos], alertsWhenOut: true, canViewCosts: true)
        #expect(s == .vencidos)
    }

    @Test func orderFollowsTheBoard() {
        let s = ProductRowState.top(active: [.margenBajo, .stockBajo, .porVencer, .pausados], alertsWhenOut: true, canViewCosts: true)
        #expect(s == .pausados)
    }

    @Test func slowMoverAtZeroIsNotTheTopState() {
        #expect(ProductRowState.top(active: [.sinExistencia], alertsWhenOut: false, canViewCosts: true) == nil)
    }

    @Test func marginIsHiddenFromACashier() {
        #expect(ProductRowState.top(active: [.margenBajo], alertsWhenOut: true, canViewCosts: false) == nil)
        #expect(ProductRowState.top(active: [.margenBajo], alertsWhenOut: true, canViewCosts: true) == .margenBajo)
    }

    @Test func railOnlyOnUrgentStates() {
        #expect(ProductRowState.vencidos.rail == .critical)
        #expect(ProductRowState.sinExistencia.rail == .critical)
        #expect(ProductRowState.porVencer.rail == .caution)
        #expect(ProductRowState.stockBajo.rail == .caution)
        #expect(ProductRowState.sinVenta.rail == nil)
        #expect(ProductRowState.margenBajo.rail == nil)
        #expect(ProductRowState.pausados.rail == nil)
    }
}

struct BranchStockLineTests {
    private func store(_ name: String, _ qty: Int, _ tone: Tone = .neutral) -> BranchStock {
        BranchStock(shortName: name, quantity: qty, tone: tone)
    }

    @Test func twoStoresThisOneFirstAndColoredByItsOwnState() {
        let parts = BranchStockLine.parts(current: store("Lolita", 0, .critical), others: [store("Oriente", 6)])
        #expect(parts == [
            BranchStockLine.Part(text: "Lolita 0", tone: .critical, strong: true),
            BranchStockLine.Part(text: " · Oriente 6", tone: .neutral, strong: false),
        ])
    }

    @Test func moreThanTwoStoresCollapseTheRest() {
        let parts = BranchStockLine.parts(current: store("Oriente", 6), others: [store("Lolita", 2), store("Centro", 3)])
        #expect(parts.map(\.text) == ["Oriente 6", " · otras 5"])
    }

    @Test func aSingleStoreHasNoTail() {
        #expect(BranchStockLine.parts(current: store("Oriente", 6), others: []).map(\.text) == ["Oriente 6"])
    }
}
