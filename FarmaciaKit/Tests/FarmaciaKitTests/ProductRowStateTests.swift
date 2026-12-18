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

struct RowStateForFilterTests {
    @Test func eachChipShowsItsOwnState() {
        #expect(ProductRowState.shown(for: .outOfStock, active: [.sinExistencia]) == .sinExistencia)
        #expect(ProductRowState.shown(for: .lowStock, active: [.stockBajo]) == .stockBajo)
        #expect(ProductRowState.shown(for: .lowMargin, active: [.margenBajo]) == .margenBajo)
        #expect(ProductRowState.shown(for: .paused, active: [.pausados]) == .pausados)
        #expect(ProductRowState.shown(for: .atRisk, active: [.sinVenta]) == .sinVenta)
    }

    @Test func porVencerShowsExpiredFirstThenSoon() {
        #expect(ProductRowState.shown(for: .expiringSoon, active: [.vencidos, .porVencer]) == .vencidos)
        #expect(ProductRowState.shown(for: .expiringSoon, active: [.porVencer]) == .porVencer)
    }

    @Test func aChipWhoseStateTheRowLacksStillShowsTheChipsState() {
        // The server decides membership (e.g. at-risk comes from aging); the row line falls back gracefully.
        #expect(ProductRowState.shown(for: .atRisk, active: []) == .sinVenta)
        #expect(ProductRowState.shown(for: .expiringSoon, active: []) == .porVencer)
    }

    @Test func noChipMeansNoForcedState() {
        #expect(ProductRowState.shown(for: nil, active: [.stockBajo]) == nil)
        #expect(ProductRowState.shown(for: .all, active: [.stockBajo]) == nil)
        #expect(ProductRowState.shown(for: .inStock, active: [.stockBajo]) == nil)
        #expect(ProductRowState.shown(for: .archived, active: []) == nil)
    }
}

struct FilterBoardTitleTests {
    @Test func theBoardsNamesForTheStates() {
        #expect(ProductFilter.outOfStock.boardTitle == "Sin existencia")
        #expect(ProductFilter.lowStock.boardTitle == "Stock bajo")
        #expect(ProductFilter.expiringSoon.boardTitle == "Por vencer")
        #expect(ProductFilter.atRisk.boardTitle == "Sin venta en 90 días")
        #expect(ProductFilter.lowMargin.boardTitle == "Margen bajo")
        #expect(ProductFilter.paused.boardTitle == "Pausados")
        #expect(ProductFilter.archived.boardTitle == "Archivados")
    }

    @Test func theFiltrosListSkipsTodosAndInStockAndKeepsTheBoardsOrder() {
        let all = ProductFilter.stateList(canViewCosts: true, showsPaused: true, showsArchived: true)
        #expect(all == [.expired, .expiringSoon, .outOfStock, .lowStock, .atRisk, .lowMargin, .paused, .archived])
        let cashier = ProductFilter.stateList(canViewCosts: false, showsPaused: true, showsArchived: false)
        #expect(cashier == [.expired, .expiringSoon, .outOfStock, .lowStock, .paused])
    }

    @Test func eachStateHasItsRowStateForTheLines() {
        #expect(ProductFilter.outOfStock.dotTone == .critical)
        #expect(ProductFilter.lowStock.dotTone == .caution)
        #expect(ProductFilter.paused.dotTone == .neutral)
    }
}
