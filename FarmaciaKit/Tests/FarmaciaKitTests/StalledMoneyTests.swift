import Foundation
import Testing
@testable import FarmaciaKit

/// Alertas → Dinero detenido (GET /inventory/aging/stalled): stock on hand with no sale in 90 days or more.
struct StalledMoneyTests {
    private func item(_ id: String = "p1", units: Int = 3, cash: String = #""255.00""#, days: String = "210", codes: [String] = ["DISCOUNT", "STOP_REORDER"]) -> String {
        """
        {"productId":"\(id)","name":"\(id)","units":\(units),"cash":\(cash),"lastSoldAt":null,"daysWithoutSale":\(days),
         "actionCodes":[\(codes.map { "\"\($0)\"" }.joined(separator: ","))]}
        """
    }
    private func group(_ code: String, products: Int, cash: String = "100.00", _ items: String...) -> String {
        #"{"group":"\#(code)","products":\#(products),"cash":"\#(cash)","items":[\#(items.joined(separator: ","))]}"#
    }
    private func money(products: Int = 853, cash: String = "61087.00", _ groups: String...) throws -> StalledMoney {
        try JSONDecoder().decode(StalledMoney.self, from: Data(#"{"total":{"products":\#(products),"cash":"\#(cash)"},"groups":[\#(groups.joined(separator: ","))]}"#.utf8))
    }
    private func first(_ json: String, in code: String = "OVER_180") throws -> StalledMoney.Item {
        try #require(try money(group(code, products: 1, json)).groups.first?.items.first)
    }

    @Test("the total is the server's, never the sum of the rows it sent")
    func total() throws {
        let m = try money(group("OVER_180", products: 438, cash: "32885.00", item()))
        #expect(m.products == 853)
        #expect(m.cash == 61087)
        #expect(m.groups.first?.products == 438)
        #expect(m.groups.first?.cash == 32885)
    }

    @Test("the groups go hardest first, whatever order they come in; empty and unknown ones are left out")
    func groups() throws {
        let m = try money(group("NO_SALE", products: 1, item("c")), group("NEW", products: 1, item("x")), group("DAYS_90_179", products: 0),
                          group("OVER_180", products: 1, item("a")))
        #expect(m.groups.map(\.title) == ["180 días o más", "Sin venta registrada"])
        #expect(m.groups.map(\.tag) == ["180+ DÍAS", "SIN VENTA"])
        #expect(m.groups.map(\.tone) == [.critical, .caution])
    }

    @Test("Alertas shows the first two of the hardest groups")
    func worst() throws {
        let m = try money(group("OVER_180", products: 1, item("a")), group("DAYS_90_179", products: 2, item("b"), item("c")))
        #expect(m.worst.map(\.item.id) == ["a", "b"])
        #expect(m.worst.map(\.group.tag) == ["180+ DÍAS", "90-179 DÍAS"])
    }

    @Test("a row says the days without a sale and the units")
    func row() throws {
        let row = try first(item())
        #expect(row.detail == "210 días sin venta · 3 uds")
        #expect(row.action == "Baja el precio y deja de pedirlo")
        #expect(row.cash == 255)
    }

    @Test("without a sale on record only the units: never that it hasn't sold, nor a receiving date the opening stock doesn't have")
    func noSale() throws {
        let row = try first(item(units: 1, days: "null", codes: ["REVIEW_ASSORTMENT"]), in: "NO_SALE")
        #expect(row.detail == "1 ud")
        #expect(row.action == "Revisa si todavía se vende aquí")
    }

    @Test("every action has Spanish text; an unknown one is skipped", arguments: [
        (["DISCOUNT", "TRANSFER"], "Baja el precio o traspásalo a otra sucursal"),
        (["PRICE_REVIEW"], "Revisa el precio"),
        (["STOP_REORDER"], "Deja de pedirlo"),
        (["NEW_CODE", "STOP_REORDER"], "Deja de pedirlo"),
        (["NEW_CODE"], nil)
    ] as [([String], String?)])
    func actions(codes: [String], text: String?) throws {
        #expect(try first(item(codes: codes)).action == text)
    }

    @Test("the next page goes after the rows shown, and a product that moved between pages isn't repeated")
    func paging() throws {
        var m = try money(group("OVER_180", products: 5, item("a"), item("b"), item("c")))
        #expect(m.groups[0].remaining == 2)
        #expect(m.groups[0].nextOffset == 3)
        let page = try money(group("OVER_180", products: 5, item("c"), item("d")))
        m.append(page, to: .over180)
        #expect(m.groups[0].items.map(\.id) == ["a", "b", "c", "d"])
        #expect(m.groups[0].nextOffset == 5)
        #expect(m.groups[0].remaining == 0)
    }

    @Test("an empty page ends the group, so its button can't load forever")
    func emptyPage() throws {
        var m = try money(group("OVER_180", products: 5, item("a")))
        m.append(try money(group("OVER_180", products: 5)), to: .over180)
        #expect(m.groups[0].remaining == 0)
    }

    @Test("coming back from a product asks for as many rows as were open, up to the server's page")
    func reopen() throws {
        var m = try money(group("OVER_180", products: 400, item("a")), group("NO_SALE", products: 1, item("z")))
        #expect(m.openPages.isEmpty)
        m.append(try money(group("OVER_180", products: 400, item("b"), item("c"))), to: .over180)
        #expect(m.openPages == [.init(group: .over180, limit: 3)])
    }

    @Test("a reload puts the longer page back in place of the first rows")
    func reload() throws {
        var m = try money(group("OVER_180", products: 9, item("a"), item("b")))
        m.reopen(try money(group("OVER_180", products: 9, item("a"), item("b"), item("d"))), .over180)
        #expect(m.groups[0].items.map(\.id) == ["a", "b", "d"])
        #expect(m.groups[0].remaining == 6)
        #expect(m.openPages == [.init(group: .over180, limit: 3)])
    }
}
