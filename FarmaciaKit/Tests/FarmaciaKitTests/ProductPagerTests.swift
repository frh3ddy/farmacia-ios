import Testing
@testable import FarmaciaKit

// The quick sheet's ‹ 3 de 12 › paging and the "N más fuera de <chip>" row (board `Productos.dc.html`).
struct ProductPagerTests {
    private let ids = (1...12).map { "p\($0)" }

    @Test func firstOfTwelveHasNoPrevious() {
        let pager = ProductPager(ids: ids, current: "p1")
        #expect(pager.position == "1 de 12")
        #expect(pager.previous == nil)
        #expect(pager.next == "p2")
    }

    @Test func lastHasNoNext() {
        let pager = ProductPager(ids: ids, current: "p12")
        #expect(pager.position == "12 de 12")
        #expect(pager.next == nil)
        #expect(pager.previous == "p11")
    }

    @Test func aProductOutsideTheListHasNoPagingAtAll() {
        let pager = ProductPager(ids: ids, current: "created-elsewhere")
        #expect(pager.position == nil)
        #expect(pager.previous == nil)
        #expect(pager.next == nil)
    }

    @Test func aSingleProductListPagesNowhere() {
        let pager = ProductPager(ids: ["only"], current: "only")
        #expect(pager.position == "1 de 1")
        #expect(pager.previous == nil)
        #expect(pager.next == nil)
    }
}

struct OutsideChipNoteTests {
    @Test func searchAndChipWithHiddenMatches() {
        let note = OutsideChipNote.make(search: "suero", chipLabel: "Vencidos", matchesWithoutChip: 3, matchesWithChip: 2)
        #expect(note == "1 más fuera de Vencidos")
    }

    @Test func nothingHiddenNoNote() {
        #expect(OutsideChipNote.make(search: "suero", chipLabel: "Vencidos", matchesWithoutChip: 2, matchesWithChip: 2) == nil)
    }

    @Test func needsBothASearchAndAChip() {
        #expect(OutsideChipNote.make(search: "", chipLabel: "Vencidos", matchesWithoutChip: 9, matchesWithChip: 2) == nil)
        #expect(OutsideChipNote.make(search: "   ", chipLabel: "Vencidos", matchesWithoutChip: 9, matchesWithChip: 2) == nil)
        #expect(OutsideChipNote.make(search: "suero", chipLabel: nil, matchesWithoutChip: 9, matchesWithChip: 2) == nil)
    }
}
