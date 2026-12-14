import Foundation
import Testing
@testable import FarmaciaKit

struct ScanSessionTests {
    private func received(_ id: String, _ name: String, qty: Int, before: Int, cost: Double?, price: Double? = nil, receivingId: String? = nil) -> ScanSession.Item {
        .init(productId: id, name: name, quantity: qty, before: before, unitCost: cost, newPrice: price, receivingId: receivingId)
    }
    private func counted(_ id: String, _ name: String, counted: Int, system: Int, cost: Double? = 10) -> ScanSession.Item {
        .init(productId: id, name: name, quantity: counted, before: system, unitCost: cost, newPrice: nil, receivingId: nil)
    }
    private var reception: ScanSession { ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente") }
    private var count: ScanSession { ScanSession(kind: .count, store: "Oriente") }

    @Test("given a reception of two products, should total the units and the spend (units × cost)")
    func receiveTotals() {
        var s = reception
        s.add(received("a", "Aspirina", qty: 10, before: 5, cost: 12.5))
        s.add(received("b", "Ibuprofeno", qty: 5, before: 0, cost: 20))
        #expect(s.units == 15)
        #expect(s.spend == 225)
        #expect(s.items.count == 2)
    }

    @Test("given a reception, the title names the supplier and the store, and the subtitle counts products and units")
    func receiveTitles() {
        var s = reception
        #expect(s.title == "Recepción de Moscoso · Oriente")
        s.add(received("a", "Aspirina", qty: 1, before: 5, cost: 12.5))
        #expect(s.subtitle == "1 producto · 1 ud")
        s.add(received("b", "Ibuprofeno", qty: 5, before: 0, cost: 20))
        #expect(s.subtitle == "2 productos · 6 uds")
    }

    @Test("given a reception, the figure is the spend for who sees costs and the units for who doesn't")
    func receiveFigure() {
        var s = reception
        s.add(received("a", "Aspirina", qty: 10, before: 5, cost: 12.5))
        #expect(s.figure(canSeeCosts: true) == "$125.00")
        #expect(s.figure(canSeeCosts: false) == "10 uds")
    }

    @Test("given a received row, should read before → after uds, the cost for who sees it, and a new price when one was set")
    func receiveRow() {
        let item = received("a", "Aspirina", qty: 10, before: 5, cost: 12.5, price: 25)
        #expect(item.detail(canSeeCosts: true, mode: .receive) == "5 → 15 uds · $12.50 c/u · precio $25.00")
        // The cost is the only thing hidden: a price change shows for everyone, as on the board.
        #expect(item.detail(canSeeCosts: false, mode: .receive) == "5 → 15 uds · precio $25.00")
        #expect(received("c", "Loratadina", qty: 2, before: 1, cost: 9).detail(canSeeCosts: false, mode: .receive) == "1 → 3 uds")
        #expect(received("b", "Ibuprofeno", qty: 5, before: 0, cost: 20).detail(canSeeCosts: true, mode: .receive) == "0 → 5 uds · $20.00 c/u")
    }

    @Test("given a count, the same product counted again replaces its line instead of adding another")
    func countReplaces() {
        var s = count
        s.add(counted("a", "Aspirina", counted: 8, system: 10))
        s.add(counted("a", "Aspirina", counted: 9, system: 10))
        #expect(s.items.count == 1)
        #expect(s.items[0].quantity == 9)
    }

    @Test("given a count, the title, the subtitle and the figure follow the differences")
    func countSummary() {
        var s = count
        #expect(s.title == "Conteo en Oriente")
        s.add(counted("a", "Aspirina", counted: 8, system: 10, cost: 10))
        s.add(counted("b", "Ibuprofeno", counted: 5, system: 5))
        s.add(counted("c", "Loratadina", counted: 7, system: 6, cost: 4))
        #expect(s.subtitle == "3 contados · 2 con diferencia")
        #expect(s.differences == 2)
        #expect(s.differenceValue == -16)
        #expect(s.figure(canSeeCosts: true) == "−$16.00")
        #expect(s.figure(canSeeCosts: false) == "2 dif.")
    }

    @Test("given a count with nothing off, the figure says sin diferencias; and a gain shows a plus")
    func countFigureEdges() {
        var s = count
        s.add(counted("a", "Aspirina", counted: 10, system: 10))
        #expect(s.figure(canSeeCosts: true) == "sin diferencias")
        s.add(counted("b", "Ibuprofeno", counted: 7, system: 5, cost: 3))
        #expect(s.figure(canSeeCosts: true) == "+$6.00")
    }

    @Test("given count rows, should read system and counted, with the difference as the figure")
    func countRow() {
        let off = counted("a", "Aspirina", counted: 8, system: 10)
        #expect(off.detail(canSeeCosts: true, mode: .count) == "sistema 10 · contado 8")
        #expect(off.difference == -2)
        #expect(off.differenceText == "−2")
        #expect(counted("b", "Ibuprofeno", counted: 5, system: 5).differenceText == "=")
        #expect(counted("c", "Loratadina", counted: 7, system: 6).differenceText == "+1")
    }

    @Test("given an undo of a receiving, should drop that line by its receiving id and leave the others")
    func undo() {
        var s = reception
        s.add(received("a", "Aspirina", qty: 10, before: 5, cost: 12.5, receivingId: "r1"))
        s.add(received("b", "Ibuprofeno", qty: 5, before: 0, cost: 20, receivingId: "r2"))
        s.remove(receivingId: "r2")
        #expect(s.items.map(\.productId) == ["a"])
        s.remove(receivingId: "nope")
        #expect(s.items.count == 1)
    }

    @Test("given a session with lines, the close button says Terminar (summary first); an empty one says Cancelar")
    func closeLabel() {
        var s = reception
        #expect(s.closeLabel == "Cancelar")
        #expect(s.isEmpty)
        s.add(received("a", "Aspirina", qty: 1, before: 5, cost: 12.5))
        #expect(s.closeLabel == "Terminar")
        #expect(!s.isEmpty)
    }

    @Test("given a reception, adding a product twice keeps both lines (two lots), unlike a count")
    func receiveKeepsBoth() {
        var s = reception
        s.add(received("a", "Aspirina", qty: 10, before: 5, cost: 12.5))
        s.add(received("a", "Aspirina", qty: 4, before: 15, cost: 12.5))
        #expect(s.items.count == 2)
        #expect(s.units == 14)
    }
}
