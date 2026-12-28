import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Movimientos de un producto")
struct MovementListTests {
    private let mexico = TimeZone(identifier: "America/Mexico_City")!
    private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

    private var newest: Movement { Movement(id: "r10", kind: .receiving, quantity: 1, date: date("2026-11-10T21:27:00Z"), supplier: "Moscoso", unitCost: "155.10", totalCost: "155.10") }
    private var count: Movement { Movement(id: "c5", kind: .adjustment(.found), quantity: -1, date: date("2026-11-05T19:29:00Z")) }
    private var older: Movement { Movement(id: "r2", kind: .receiving, quantity: 5, date: date("2026-11-02T21:04:00Z"), supplier: "Moscoso", unitCost: "152.56", totalCost: "762.80") }
    private var found: Movement { Movement(id: "e4", kind: .adjustment(.found), quantity: 5, date: date("2026-09-04T16:49:00Z")) }
    private var list: MovementList { MovementList(receivings: [older, newest], adjustments: [found, count]) }

    @Test("given a receiving, should read as on the board")
    func receivingRow() {
        #expect(older.title == "Recepción")
        #expect(older.meta(timeZone: mexico) == "Moscoso · 2 nov · 3:04 p.m.")
        #expect(older.quantityText == "+5")
        #expect(older.costLine(canViewCosts: true) == "5 uds × $152.56 · $762.80")
        #expect(newest.costLine(canViewCosts: true) == "1 ud × $155.10 · $155.10")
    }

    @Test("given someone who can't see costs, or an adjustment, should have no cost line")
    func noCost() {
        #expect(older.costLine(canViewCosts: false) == nil)
        #expect(found.costLine(canViewCosts: true) == nil)
    }

    @Test("given an adjustment, should use its type and a real minus sign")
    func adjustmentRow() {
        #expect(count.title == "Encontrado")
        #expect(count.quantityText == "−1")
        #expect(count.meta(timeZone: mexico) == "5 nov · 1:29 p.m.")
        #expect(Movement(id: "z", kind: .adjustment(.countCorrection), quantity: 0, date: .now).quantityText == "0")
    }

    @Test("given a note the server wrote, should hide its codes; what a person wrote stays", arguments: [
        (AdjustmentType.transferIn, "Transfer b7502af9-e493-4983-b386-01d39bb43cbf receive", nil, nil),
        (.transferOut, "Transfer to Farmacia Lolita", nil, "A Farmacia Lolita"),
        (.transferOut, "Transfer b7502af9-e493-4983-b386-01d39bb43cbf", "Va en la caja azul", "Va en la caja azul"),
        (.autoSaleCover, "Auto-covered to fulfill a Square sale that exceeded recorded stock", "squareId=Cm1VeC0o2q2F", nil),
        (.returnType, "devolución", "saleId=b7502af9", nil),
        (.countCorrection, nil, "Uso personal ", "Uso personal"),
        (.damage, "Se cayó", "Frasco roto", "Se cayó"),
        (.damage, "  ", nil, nil),
    ] as [(AdjustmentType, String?, String?, String?)])
    func note(type: AdjustmentType, reason: String?, notes: String?, shown: String?) {
        #expect(type.note(reason: reason, notes: notes) == shown)
    }

    @Test("given an adjustment, should be named as on the boards", arguments: [
        (AdjustmentType.expired, "Merma · Vencido"), (.damage, "Merma · Dañado"), (.theft, "Merma · Robo"), (.writeOff, "Merma · Baja"),
        (.countCorrection, "Conteo · diferencia"), (.returnType, "Devolución de cliente"), (.found, "Encontrado"),
        (.transferIn, "Traspaso recibido"), (.transferOut, "Traspaso enviado"), (.breakBulkOut, "Caja abierta"),
    ])
    func names(type: AdjustmentType, name: String) {
        #expect(Movement(id: "a", kind: .adjustment(type), quantity: -1, date: .now).title == name)
    }

    @Test("given units lost in a transfer, should name it")
    func transitLoss() {
        #expect(AdjustmentType.label("TRANSIT_LOSS") == "Faltante en traspaso")
    }

    @Test("given both lists, should mix them newest first under each month")
    func months() {
        let months = list.months(.all, timeZone: mexico)
        #expect(months.map(\.title) == ["Noviembre 2026", "Septiembre 2026"])
        #expect(months.map { $0.items.map(\.id) } == [["r10", "c5", "r2"], ["e4"]])
        #expect(list.months(.receivings, timeZone: mexico).flatMap(\.items).map(\.id) == ["r10", "r2"])
        #expect(list.months(.adjustments, timeZone: mexico).flatMap(\.items).map(\.id) == ["c5", "e4"])
    }

    @Test("given late evening on the last of the month, should use the store's month, not UTC's")
    func monthEdge() {
        let late = Movement(id: "l", kind: .receiving, quantity: 1, date: date("2026-12-01T04:00:00Z"))
        #expect(MovementList(receivings: [late], adjustments: []).months(.all, timeZone: mexico).map(\.title) == ["Noviembre 2026"])
    }

    @Test("should count each tab")
    func counts() {
        #expect(MovementList.Tab.allCases.map { list.count($0) } == ["4", "2", "2"])
    }

    @Test("given a list that failed, should never say there are none")
    func failed() {
        let half = MovementList(receivings: nil, adjustments: [found])
        #expect(half.count(.all) == nil)
        #expect(half.count(.receivings) == nil)
        #expect(half.count(.adjustments) == "1")
        #expect(half.months(.all, timeZone: mexico).flatMap(\.items).map(\.id) == ["e4"])
        #expect(half.message(.all) == "No se pudieron cargar las recepciones.")
        #expect(half.message(.receivings) == "No se pudieron cargar las recepciones.")
        #expect(half.message(.adjustments) == nil)
        #expect(MovementList(receivings: [], adjustments: nil).message(.all) == "No se pudieron cargar los ajustes.")
        #expect(MovementList(receivings: nil, adjustments: nil).message(.all) == "No se pudieron cargar los movimientos.")
    }

    @Test("given nothing yet, should say so per tab")
    func empty() {
        let none = MovementList(receivings: [], adjustments: [])
        #expect(MovementList.Tab.allCases.map { none.message($0) } == ["Sin movimientos aún", "Sin recepciones aún", "Sin ajustes aún"])
        #expect(list.message(.all) == nil)
    }

    @Test("given a list cut at the server's 100, should say there are more")
    func countAtLimit() {
        let many = (0..<100).map { Movement(id: "\($0)", kind: .receiving, quantity: 1, date: .now) }
        let list = MovementList(receivings: many, adjustments: [])
        #expect(MovementList.Tab.allCases.map { list.count($0) } == ["100+", "100+", "0"])
    }

    @Test("an opened box's note is in Spanish, not the server's English text", arguments: [
        ("Break bulk: 1 box(es) -> 20 loose units", "1 caja → 20 piezas"),
        ("Break bulk: 2 box(es) -> 1 loose units", "2 cajas → 1 pieza"),
        ("Break bulk: something new", nil),
        ("Caja golpeada", "Caja golpeada")
    ] as [(String, String?)])
    func openedBoxNote(reason: String, note: String?) {
        #expect(AdjustmentType.breakBulkIn.note(reason: reason, notes: nil) == note)
    }
}
