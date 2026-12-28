import Testing
@testable import FarmaciaKit

@Suite("Units")
struct UnitsTests {
    @Test("one piece is \"1 ud\"", arguments: [(0, "0 uds"), (1, "1 ud"), (2, "2 uds")])
    func text(count: Int, text: String) {
        #expect(Units.text(count) == text)
        let row = StoreStock.Row(id: "a", name: "Oriente", quantity: count, isCurrent: false, boxesText: nil)
        #expect(row.unitsText(adding: nil) == text)
    }
}
