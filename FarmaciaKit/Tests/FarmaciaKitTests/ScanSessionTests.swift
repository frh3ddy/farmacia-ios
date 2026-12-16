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

struct ReceivedLineTests {
    private let t = Date(timeIntervalSince1970: 2_000_000)
    private func line(id: String? = "r1", at: Date? = nil) -> ReceivedLine {
        ReceivedLine(quantity: 10, before: 5, unitCost: 12.5, newPrice: 25, receivingId: id, receivedAt: at ?? t)
    }

    @Test("given a saved receiving, the session line should carry the quantity, stock before, cost, new price and the receiving to undo")
    func itemFromLine() {
        let item = ScanSession.Item(productId: "a", name: "Aspirina", received: line())
        #expect(item.quantity == 10)
        #expect(item.before == 5)
        #expect(item.unitCost == 12.5)
        #expect(item.newPrice == 25)
        #expect(item.receivingId == "r1")
        #expect(item.detail(canSeeCosts: true, mode: .receive) == "5 → 15 uds · $12.50 c/u · precio $25.00")
    }

    @Test("given a receiving inside the hour, Deshacer should be offered; past it, or a count line, or one queued offline (no id), not")
    func canUndo() {
        let fresh = ScanSession.Item(productId: "a", name: "Aspirina", received: line())
        #expect(fresh.canUndo(now: t.addingTimeInterval(30 * 60)))
        #expect(!fresh.canUndo(now: t.addingTimeInterval(61 * 60)))
        let offline = ScanSession.Item(productId: "a", name: "Aspirina", received: line(id: nil))
        #expect(!offline.canUndo(now: t))
        let counted = ScanSession.Item(productId: "a", name: "Aspirina", quantity: 8, before: 10, unitCost: 10, newPrice: nil, receivingId: nil)
        #expect(!counted.canUndo(now: t))
    }

    @Test("given two receivings queued offline for the same product, both should stay in the session with their own identity")
    func offlineLinesKeepIdentity() {
        var s = ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente")
        s.add(ScanSession.Item(productId: "a", name: "Aspirina", received: line(id: nil)))
        s.add(ScanSession.Item(productId: "a", name: "Aspirina", received: line(id: nil)))
        #expect(s.items.count == 2)
        #expect(Set(s.items.map(\.id)).count == 2)
        #expect(s.units == 20)
    }

    @Test("given the form's stock before is unknown, the line should still total and say 0 → N rather than crash")
    func unknownBefore() {
        let l = ReceivedLine(quantity: 3, before: nil, unitCost: 4, newPrice: nil, receivingId: "r", receivedAt: t)
        let item = ScanSession.Item(productId: "a", name: "Aspirina", received: l)
        #expect(item.detail(canSeeCosts: false, mode: .receive) == "0 → 3 uds")
    }
}

struct ScanSessionFlowTests {
    private let t = Date(timeIntervalSince1970: 2_000_000)
    private func receivedItem(price: Double? = nil) -> ScanSession.Item {
        .init(productId: "a", name: "Aspirina", received: ReceivedLine(quantity: 10, before: 5, unitCost: 12.5, newPrice: price, receivingId: "r1", receivedAt: t))
    }
    private func countedItem(counted: Int, system: Int?) -> ScanSession.Item {
        .init(productId: "a", name: "Aspirina", quantity: counted, before: system, unitCost: 10, newPrice: nil, receivingId: nil)
    }

    @Test("given the same mode, supplier and store, the run should continue its session; another supplier, mode or store starts a fresh one")
    func continuing() {
        var s = ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente")
        s.add(receivedItem())
        #expect(ScanSession.continuing(s, kind: .receive(supplier: "Moscoso"), store: "Oriente").items.count == 1)
        #expect(ScanSession.continuing(s, kind: .receive(supplier: "Nadro"), store: "Oriente").items.isEmpty)
        #expect(ScanSession.continuing(s, kind: .count, store: "Oriente").items.isEmpty)
        #expect(ScanSession.continuing(s, kind: .receive(supplier: "Moscoso"), store: "Centro").items.isEmpty)
        #expect(ScanSession.continuing(nil, kind: .count, store: "Oriente").items.isEmpty)
    }

    @Test("given a receive, the toast should name the product and units, and say where and what stock became (and a new price)")
    func receiveToast() {
        #expect(receivedItem().toastTitle(mode: .receive) == "Aspirina · +10")
        #expect(receivedItem().toastDetail(mode: .receive, store: "Oriente") == "Guardado en Oriente · 5 → 15 uds")
        #expect(receivedItem(price: 25).toastDetail(mode: .receive, store: "Oriente") == "Guardado en Oriente · 5 → 15 uds · precio $25.00")
    }

    @Test("given a count, the toast should show the difference, and nothing when it matched")
    func countToast() {
        #expect(countedItem(counted: 8, system: 10).toastTitle(mode: .count) == "Aspirina · −2")
        #expect(countedItem(counted: 8, system: 10).toastDetail(mode: .count, store: "Oriente") == "Conteo guardado en Oriente · 10 → 8 uds")
        #expect(countedItem(counted: 10, system: 10).toastTitle(mode: .count) == nil)
        #expect(countedItem(counted: 4, system: nil).toastTitle(mode: .count) == "Aspirina · contados 4")
    }

    @Test("given the undo toast, only a receiving that can still be undone should show Deshacer")
    func toastUndo() {
        #expect(receivedItem().canUndo(now: t.addingTimeInterval(10)))
        #expect(!countedItem(counted: 8, system: 10).canUndo(now: t))
    }
}

struct ScanSessionTotalsTests {
    private func item(_ id: String, qty: Int, before: Int, cost: Double) -> ScanSession.Item {
        .init(productId: id, name: id, quantity: qty, before: before, unitCost: cost, newPrice: nil, receivingId: "r\(id)")
    }

    @Test("given a reception with no supplier named (each product's preferred), the title should not say 'de'")
    func untitledSupplier() {
        #expect(ScanSession(kind: .receive(supplier: nil), store: "Oriente").title == "Recepción · Oriente")
        #expect(ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente").title == "Recepción de Moscoso · Oriente")
    }

    @Test("given a reception, the summary totals should be products, units and (with costs) the spend")
    func receiveTotals() {
        var s = ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente")
        s.add(item("a", qty: 10, before: 5, cost: 12.5))
        s.add(item("b", qty: 5, before: 0, cost: 20))
        #expect(s.totals(canSeeCosts: true).map(\.label) == ["Productos", "Unidades", "Precios cambiados", "Total a costo"])
        #expect(s.totals(canSeeCosts: true).map(\.value) == ["2", "15", "0", "$225.00"])
        #expect(s.totals(canSeeCosts: false).map(\.label) == ["Productos", "Unidades", "Precios cambiados"])
    }

    @Test("given two of three lines changed the selling price, 'Precios cambiados' should say 2")
    func pricesChanged() {
        var s = ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente")
        s.add(.init(productId: "a", name: "a", quantity: 1, before: 0, unitCost: 5, newPrice: 9, receivingId: "ra"))
        s.add(.init(productId: "b", name: "b", quantity: 1, before: 0, unitCost: 5, newPrice: nil, receivingId: "rb"))
        s.add(.init(productId: "c", name: "c", quantity: 1, before: 0, unitCost: 5, newPrice: 12, receivingId: "rc"))
        #expect(s.totals(canSeeCosts: false).first { $0.label == "Precios cambiados" }?.value == "2")
    }

    @Test("given a reception or a count, the summary header and the finish button follow the board")
    func summaryHeader() {
        let r = ScanSession(kind: .receive(supplier: "Moscoso"), store: "Oriente")
        #expect(r.summaryTitle == "Recepción de Moscoso")
        #expect(r.summarySubtitle == "Entró a Oriente · hoy")
        #expect(r.finishLabel == "Terminar recepción")
        #expect(ScanSession(kind: .receive(supplier: nil), store: "Oriente").summaryTitle == "Recepción")
        let c = ScanSession(kind: .count, store: "Oriente")
        #expect(c.summaryTitle == "Conteo en Oriente")
        #expect(c.summarySubtitle == "En Oriente · hoy")
        #expect(c.finishLabel == "Terminar conteo")
    }

    @Test("given a count, the totals should be counted, with a difference, and (with costs) the value of the difference")
    func countTotals() {
        var s = ScanSession(kind: .count, store: "Oriente")
        s.add(.init(productId: "a", name: "a", quantity: 8, before: 10, unitCost: 10, newPrice: nil, receivingId: nil))
        s.add(.init(productId: "b", name: "b", quantity: 5, before: 5, unitCost: 10, newPrice: nil, receivingId: nil))
        #expect(s.totals(canSeeCosts: true).map(\.label) == ["Contados", "Con diferencia", "Diferencia a costo"])
        #expect(s.totals(canSeeCosts: true).map(\.value) == ["2", "1", "−$20.00"])
        #expect(s.totals(canSeeCosts: false).map(\.label) == ["Contados", "Con diferencia"])
    }
}
