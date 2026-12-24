import Testing
@testable import FarmaciaKit

struct LotFlowTests {
    @Test func saysWhatCameInWentOutAndIsLeft() {
        #expect(LotFlow.text(received: 24, out: 0, left: 24) == "24 recibidas · 0 salieron · 24 quedan")
    }

    @Test func singular() {
        #expect(LotFlow.text(received: 1, out: 1, left: 1) == "1 recibida · 1 salió · 1 queda")
    }
}
