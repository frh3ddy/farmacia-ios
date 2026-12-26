import Foundation
import Testing
@testable import FarmaciaKit

@Suite("The supplier picker's order")
struct SupplierOrderTests {
    private func one(_ name: String, _ receivings: Int? = nil, last: Double? = nil) -> SupplierOrder.Supplier {
        .init(id: name.lowercased(), name: name, receivings: receivings, lastReceived: last.map { Date(timeIntervalSince1970: $0) })
    }

    private func ids(_ list: [SupplierOrder.Supplier], pins: [String] = []) -> [[String]] {
        let order = SupplierOrder(list, pins: pins)
        return [order.pinned, order.mostUsed, order.all]
    }

    @Test("The five with the most receivings, then everyone A to Z")
    func mostUsed() {
        let list = [one("Zeta", 9), one("ámbar", 1), one("Beta", 3), one("Casa", 2), one("Delta", 5), one("Eco", 4), one("Fénix", 0)]
        #expect(ids(list) == [[], ["zeta", "delta", "eco", "beta", "casa"], ["ámbar", "beta", "casa", "delta", "eco", "fénix", "zeta"]])
    }

    @Test("On a tie, the most recent one, then A to Z")
    func ties() {
        #expect(ids([one("A", 2, last: 1), one("B", 2, last: 9), one("D", 2), one("C", 2)])[1] == ["b", "a", "c", "d"])
    }

    @Test("Pinned ones keep their own order and leave Frecuentes; one that no longer exists doesn't show")
    func pins() {
        let list = [one("A", 9), one("B", 8), one("C", 7)]
        #expect(ids(list, pins: ["c", "gone", "a"]) == [["c", "a"], ["b"], ["a", "b", "c"]])
    }

    @Test("Without the server's counts: pins and A to Z only")
    func oldServer() {
        #expect(ids([one("B"), one("A")], pins: ["b"]) == [["b"], [], ["a", "b"]])
    }

    @Test("Searching finds every word without accents, names that start with it first")
    func search() {
        let order = SupplierOrder([one("Distribuidora Fénix"), one("Farmacos del Fenix", 9), one("Fénix Médica"), one("Casa")], pins: ["casa"])
        #expect(order.matches(" fenix ") == ["fénix médica", "distribuidora fénix", "farmacos del fenix"])
        #expect(order.matches("medica fenix") == ["fénix médica"])
        #expect(order.matches("xyz").isEmpty)
    }

    @Test("Pinning adds at the end, pinning again removes")
    func toggle() {
        #expect(SupplierOrder.toggling("b", in: ["a"]) == ["a", "b"])
        #expect(SupplierOrder.toggling("a", in: ["a", "b"]) == ["b"])
    }

    @Test("Dragging moves among the pins on screen; the hidden ones stay saved")
    func move() {
        let order = SupplierOrder([one("A"), one("B"), one("C")], pins: ["a", "gone", "b", "c"])
        #expect(order.movingPins(from: [2], to: 0) == ["c", "a", "b", "gone"])
        #expect(order.movingPins(from: [0], to: 3) == ["b", "c", "a", "gone"])
        #expect(order.movingPins(from: [1], to: 1) == ["a", "b", "c", "gone"])
    }
}
