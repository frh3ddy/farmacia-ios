import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Movimientos de la sucursal")
struct StoreMovementsTests {
    private let mexico = TimeZone(identifier: "America/Mexico_City")!
    /// Mexico City time.
    private func at(_ text: String) -> Date { try! Date(text + ":00-06:00", strategy: .iso8601) }
    private func recv(_ id: String, _ time: String, _ qty: Int, _ cost: String, name: String = "Omeprazol", who: String? = "Dolores", from: String? = "Moscoso", failed: Bool = false) -> StoreMovements.Entry {
        .init(id: id, productId: id, productName: name, kind: .receiving, quantity: qty, date: at(time), supplier: from, person: who, unitCost: cost,
              totalCost: "\(Decimal(string: cost)! * Decimal(qty))", squareFailed: failed)
    }
    private func adj(_ id: String, _ type: AdjustmentType, _ time: String, _ qty: Int, cost: String? = nil, note: String? = nil, name: String = "Gasa") -> StoreMovements.Entry {
        .init(id: id, productId: id, productName: name, kind: .adjustment(type), quantity: qty, date: at(time), person: "Fredy", note: type.note(reason: note, notes: nil), destination: type.destination(reason: note), totalCost: cost)
    }
    private func rows(_ entries: [StoreMovements.Entry]) -> [StoreMovements.Row] { StoreMovements.rows(entries, timeZone: mexico) }
    private var moscoso: [StoreMovements.Entry] {
        [recv("r1", "2026-11-23T10:12", 12, "27.40"), recv("r2", "2026-11-23T10:15", 6, "192.51", name: "Flanax", failed: true),
         recv("r3", "2026-11-23T10:21", 4, "41"), recv("r4", "2026-11-23T10:40", 3, "70")]
    }

    @Test("given receivings by one person from one supplier under 30 min apart, should be one row")
    func group() throws {
        let row = try #require(rows(moscoso.shuffled()).first)
        #expect(rows(moscoso).count == 1)
        #expect(row.entries.map(\.id) == ["r1", "r2", "r3", "r4"])
        #expect(row.title == "Recepción · Moscoso")
        #expect(row.subtitle == "4 productos · $1,857.86 a costo")
        #expect(row.meta(timeZone: mexico) == "Dolores · 10:12 – 10:40 a.m.")
        #expect(row.quantity == 25)
        #expect(row.squareTag == "1 sin enviar a Square")
        #expect(row.entries[0].detail(timeZone: mexico) == "12 uds × $27.40 · 10:12 a.m.")
    }

    @Test("the 30 min count from the last product, and exactly 30 starts another row")
    func window() {
        let slow = [recv("a", "2026-11-23T10:00", 1, "1"), recv("b", "2026-11-23T10:29", 1, "1"), recv("c", "2026-11-23T10:58", 1, "1"), recv("d", "2026-11-23T11:28", 1, "1")]
        #expect(rows(slow).map { $0.entries.map(\.id) } == [["d"], ["a", "b", "c"]])
    }

    @Test("given another person, supplier or day, should not be joined; one in between doesn't split a group")
    func notJoined() {
        #expect(rows([recv("a", "2026-11-23T10:00", 1, "1"), recv("b", "2026-11-23T10:05", 1, "1", who: "Fredy")]).count == 2)
        #expect(rows([recv("a", "2026-11-23T10:00", 1, "1"), recv("b", "2026-11-23T10:05", 1, "1", from: "Nadro")]).count == 2)
        #expect(rows([recv("a", "2026-11-23T23:50", 1, "1"), recv("b", "2026-11-24T00:05", 1, "1")]).count == 2)
        let mixed = rows([recv("a", "2026-11-23T10:00", 1, "1"), recv("n", "2026-11-23T10:05", 1, "1", from: "Nadro"), recv("b", "2026-11-23T10:10", 1, "1")])
        #expect(Set(mixed.map { $0.entries.map(\.id) }) == [["a", "b"], ["n"]])
    }

    @Test("given a transfer of several products, should be one row; losses are never joined")
    func transfers() {
        let sent = rows([adj("a", .transferOut, "2026-11-22T16:40", -4, note: "Transfer to Farmacia Lolita"), adj("b", .transferOut, "2026-11-22T16:40", -5, note: "Transfer to Farmacia Lolita")])
        #expect(sent.map(\.title) == ["Traspaso a Farmacia Lolita"])
        #expect(sent.first?.subtitle == "2 productos")
        #expect(sent.first?.meta(timeZone: mexico) == "Fredy · 4:40 p.m.")
        #expect(rows([adj("a", .expired, "2026-11-22T16:40", -1), adj("b", .expired, "2026-11-22T16:41", -1)]).count == 2)
    }

    @Test("given a transfer's own reason, should show it as a note, not as a store")
    func customReason() {
        let row = rows([adj("a", .transferOut, "2026-11-22T16:40", -4, note: "A petición de Ana")])[0]
        #expect(row.title == "Traspaso enviado")
        #expect(row.meta(timeZone: mexico) == "Fredy · 4:40 p.m. · A petición de Ana")
    }

    @Test("given one product from two lots, should count it once")
    func distinctProducts() {
        func line(_ id: String, _ product: String) -> StoreMovements.Entry {
            .init(id: id, productId: product, productName: product, kind: .adjustment(.transferIn), quantity: 2, date: at("2026-11-22T16:40"), person: "Fredy")
        }
        #expect(rows([line("1", "Gasa"), line("2", "Gasa"), line("3", "Venda")])[0].subtitle == "2 productos")
        #expect(rows([line("1", "Gasa"), line("2", "Gasa")])[0].subtitle == "Gasa")
    }

    @Test("given a loss, should show its cost and note; what comes in shows no cost")
    func adjustment() {
        let loss = rows([adj("a", .damage, "2026-11-23T09:05", -2, cost: "21.7000", note: "Frasco roto")])[0]
        #expect(loss.title == "Merma · Dañado")
        #expect(loss.subtitle == "Gasa · $21.70 a costo")
        #expect(loss.meta(timeZone: mexico) == "Fredy · 9:05 a.m. · Frasco roto")
        #expect(loss.squareTag == nil)
        #expect(rows([adj("a", .found, "2026-11-23T09:05", 2, cost: "21.70")])[0].subtitle == "Gasa")
    }

    @Test("given no supplier or person, should leave them out")
    func missing() {
        let row = rows([recv("a", "2026-11-23T10:00", 1, "1", who: nil, from: nil)])[0]
        #expect(row.title == "Recepción")
        #expect(row.meta(timeZone: mexico) == "10:00 a.m.")
    }

    @Test("should put each type under its chip")
    func kinds() {
        let types: [AdjustmentType] = [.theft, .transitLoss, .countCorrection, .openingCount, .returnType, .found, .breakBulkOut, .transferIn]
        #expect(types.map { StoreMovements.Kind(.adjustment($0)) } == [.losses, .losses, .counts, .counts, .adjustments, .adjustments, .adjustments, .transfers])
        #expect(StoreMovements.Kind(.receiving) == .receivings)
    }

    @Test("should list the days newest first, with what came in and went out")
    func days() {
        let all = rows(moscoso + [adj("x", .expired, "2026-11-23T09:05", -2), adj("y", .countCorrection, "2026-11-22T18:40", -1), recv("z", "2026-11-20T15:05", 20, "11.22")])
        let days = StoreMovements.days(all, now: at("2026-11-23T20:00"), timeZone: mexico)
        #expect(days.map(\.title) == ["Hoy · lun 23 nov", "Ayer · dom 22 nov", "Vie 20 nov"])
        #expect(days.map(\.sum) == ["+25 · −2", "−1", "+20"])
        #expect(days[0].rows.map(\.id) == ["r1", "x"])
    }

    @Test("given a search, should match product, supplier, person or note without accents, every word")
    func search() {
        let all = rows([recv("a", "2026-11-23T10:00", 1, "1", name: "Ácido fólico"), adj("b", .damage, "2026-11-23T09:05", -2, note: "Frasco roto")])
        #expect(StoreMovements.search(all, "acido dolores").map(\.id) == ["a"])
        #expect(StoreMovements.search(all, "FRASCO").map(\.id) == ["b"])
        #expect(StoreMovements.search(all, "moscoso fredy").isEmpty)
        #expect(StoreMovements.search(all, "  ").count == 2)
    }

    @Test("Hoy, 7 and 30 days count today")
    func periods() {
        let now = at("2026-11-23T20:00")
        #expect(StoreMovements.Period.allCases.map { $0.start(now: now, timeZone: mexico) } == [at("2026-11-23T00:00"), at("2026-11-17T00:00"), at("2026-10-25T00:00")])
    }

    @Test("given the first day of a report, the shortest period that reaches it; none when it's too far back",
          arguments: [("2026-12-25", StoreMovements.Period.today), ("2026-12-24", .week), ("2026-12-19", .week),
                      ("2026-12-18", .month), ("2026-11-26", .month), ("2026-11-25", nil), ("x", nil)])
    func reaching(day: String, expected: StoreMovements.Period?) throws {
        let mexico = try #require(TimeZone(identifier: "America/Mexico_City"))
        // Dec 25, 9:00 p.m. in Mexico City: already the 26th in GMT.
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-26T03:00:00Z"))
        #expect(StoreMovements.Period.reaching(day, now: now, timeZone: mexico) == expected)
    }
}
