import Foundation
import Testing
@testable import FarmaciaKit

/// Alertas → Dinero detenido (GET /inventory/aging/signals): Spanish built from the server's codes.
struct StalledMoneyTests {
    private func signal(_ type: String = "AT_RISK", id: String = "p1", entity: String = "PRODUCT", codes: [String] = ["DISCOUNT", "STOP_REORDER", "PRICE_REVIEW", "TRANSFER"],
                        days: String = "210", units: String = "3", cash: String = "255") -> String {
        """
        {"type":"\(type)","severity":"HIGH","entityType":"\(entity)","entityId":"\(id)","entityName":"\(id)","message":"Product has…","recommendedActions":["Discount immediately"],
         "actionCodes":[\(codes.map { "\"\($0)\"" }.joined(separator: ","))],"days":\(days),"units":\(units),"cashAtRisk":\(cash)}
        """
    }
    private func money(_ signals: String..., total: Int? = nil) throws -> StalledMoney {
        try JSONDecoder().decode(StalledMoney.self, from: Data(#"{"signals":[\#(signals.joined(separator: ","))],"total":\#(total ?? signals.count)}"#.utf8))
    }

    @Test("a signal becomes a Spanish row: tag, days on the shelf, units, what to do")
    func row() throws {
        let item = try #require(try money(signal()).items.first)
        #expect(item.tag == "EN RIESGO")
        #expect(item.tone == .critical)
        #expect(item.detail == "210 días en anaquel · 3 uds")
        #expect(item.action == "Baja el precio y deja de pedirlo")
        #expect(item.cash == 255)
        #expect(item.productId == "p1")
    }

    @Test("every action the server can send has Spanish text", arguments: [
        (["DISCOUNT", "TRANSFER"], "Baja el precio o traspásalo a otra sucursal"),
        (["PRICE_REVIEW", "TRANSFER"], "Revisa el precio o traspásalo a otra sucursal"),
        (["STOP_REORDER"], "Deja de pedirlo"),
        (["PRICE_REVIEW", "RENEGOTIATE_SUPPLIER", "REVIEW_PURCHASING"], "Revisa el precio y negocia con el proveedor"),
        (["REVIEW_PURCHASING"], "Revisa cuánto pides"),
        (["REDUCE_PURCHASING", "ADJUST_ASSORTMENT", "REVIEW_CATEGORY"], "Pide menos y ajusta el surtido"),
        (["REVIEW_CATEGORY"], "Revisa la categoría")
    ])
    func actions(codes: [String], text: String) throws {
        #expect(try money(signal(codes: codes)).items.first?.action == text)
    }

    @Test("an unknown code or type is skipped, never shown in English")
    func unknown() throws {
        #expect(try money(signal(codes: ["NEW_CODE", "STOP_REORDER"])).items.first?.action == "Deja de pedirlo")
        #expect(try money(signal(codes: ["NEW_CODE"])).items.first?.action == nil)
        #expect(try money(signal("NEW_TYPE"), signal(id: "p2")).items.map(\.name) == ["p2"])
    }

    @Test("an older server without codes, days or units still lists the product")
    func olderServer() throws {
        let old = #"{"type":"SLOW_MOVING_EXPENSIVE","severity":"HIGH","entityType":"PRODUCT","entityId":"p","entityName":"P","message":"m","recommendedActions":[],"cashAtRisk":null}"#
        let item = try #require(try money(old).items.first)
        #expect(item.tag == "LENTO")
        #expect(item.tone == .caution)
        #expect(item.detail == nil)
        #expect(item.cash == nil)
    }

    @Test("EN RIESGO goes before LENTO, and a product with both shows once and counts once")
    func dedupe() throws {
        let m = try money(signal("SLOW_MOVING_EXPENSIVE", id: "a", cash: "6000"), signal(id: "b", cash: "300"), signal(id: "a", cash: "200"))
        #expect(m.items.map(\.name) == ["b", "a"])
        #expect(m.items.map(\.tag) == ["EN RIESGO", "EN RIESGO"])
        // AT_RISK counts only the old lots' money; the row shows all its units, so all their cost.
        #expect(m.items[1].cash == 6000)
        #expect(m.total == 6300)
    }

    @Test("an overstocked category goes last, opens nothing and isn't added to the products' total")
    func category() throws {
        let m = try money(signal("OVERSTOCKED_CATEGORY", id: "c", entity: "CATEGORY", codes: [], days: "52.3", units: "80", cash: "20000"), signal(id: "a"))
        #expect(m.items.map(\.tag) == ["EN RIESGO", "SOBRESTOCK"])
        #expect(m.items[1].productId == nil)
        #expect(m.items[1].detail == "52 días en promedio · 80 uds")
        #expect(m.total == 255)
    }

    @Test("given only a category, should show no total instead of $0.00")
    func onlyCategory() throws {
        #expect(try money(signal("OVERSTOCKED_CATEGORY", id: "c", entity: "CATEGORY")).total == nil)
    }

    @Test("given the server cut the list, should not show a total that is short")
    func truncated() throws {
        #expect(try money(signal(), total: 300).total == nil)
    }
}
