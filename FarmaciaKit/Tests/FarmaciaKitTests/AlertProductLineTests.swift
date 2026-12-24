import Foundation
import Testing
@testable import FarmaciaKit

/// What a product row says in an Alertas list: why it's there, and the figure.
struct AlertProductLineTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)
    private func line(_ list: AlertList, _ alert: StockAlert? = nil, stock: Int = 0, price: Double? = nil, cost: Double? = nil) -> AlertProductLine {
        AlertProductLine(list: list, alert: alert, stock: stock, price: price, cost: cost, now: now)
    }

    @Test("out of stock: how fast it sells, Agotado and since when")
    func out() {
        let l = line(.out, StockAlert(level: .out, priority: 3, zeroSince: now.addingTimeInterval(-5 * 86_400)))
        #expect(l.detail == "Vende ~3 al día")
        #expect(l.figure == "Agotado")
        #expect(l.figureNote == "hace 5 días")
        #expect(l.tone == .critical)
        #expect(line(.out, StockAlert(level: .out, priority: 3)).figureNote == nil)
    }

    @Test("low stock: how long it lasts and how many are left")
    func low() {
        let l = line(.low, StockAlert(level: .low, priority: 0.25, rate: 1), stock: 4)
        #expect(l.detail == "Vende ~1 al día · alcanza para ~4 días")
        #expect(l.figure == "Quedan 4")
        #expect(l.tone == .caution)
        #expect(line(.low, StockAlert(level: .low, priority: 1), stock: 1).figure == "Queda 1")
    }

    @Test("low margin: price and cost, the percent and the pesos it earns")
    func margin() {
        let l = line(.lowMargin, price: 58, cost: 47)
        #expect(l.detail == "Precio $58.00 · costo $47.00")
        #expect(l.figure == "19.0%")
        #expect(l.figureNote == "gana $11.00")
        #expect(line(.lowMargin, price: 40, cost: 50).figureNote == "pierde $10.00")
        #expect(line(.lowMargin, price: 40, cost: 50).tone == .critical)
        #expect(line(.lowMargin, price: 58).figure == nil)
    }

    @Test("paused: why, what's left, and no alarm color")
    func paused() {
        let l = line(.paused, StockAlert(level: .none, paused: true, pauseReason: .slowMover), stock: 2)
        #expect(l.detail == "Se vende poco")
        #expect(l.figure == "2 uds")
        #expect(l.tone == .neutral)
    }
}
