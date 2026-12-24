import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Conteo general: report and profit choice")
struct StockCountReportTests {
    private let mexico = TimeZone(identifier: "America/Mexico_City")!

    private func report(_ products: String = "", net: Double = 0, open: Bool = true, choice: String = "null", can: Bool = true,
                        complete: Bool = true, unknown: Int = 0, uncounted: String = "[]") throws -> StockCountReport {
        let json = """
        {"count":{"id":"c1","locationId":"l1","startedAt":"2026-12-20T15:00:00.000Z","endedAt":\(open ? "null" : "\"2027-01-01T03:00:00.000Z\""),
        "affectsProfit":\(choice),"canAffectProfit":\(can),"complete":\(complete)},
        "totals":{"countedProducts":12,"missingUnits":5,"missingCost":80.5,"extraUnits":1,"extraCost":10,"netCost":\(net),
        "unknownCostProducts":\(unknown),"uncountedProducts":null,"zeroedProducts":2},
        "products":[\(products)],"uncounted":\(uncounted),"zeroed":[{"productId":"z","name":"Z"}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter.date(from: text)!
        }
        return try decoder.decode(StockCountReport.self, from: Data(json.utf8))
    }

    private func product(_ id: String, _ units: Int, _ cost: Double, unknown: Bool = false) -> String {
        #"{"productId":"\#(id)","name":"\#(id)","units":\#(units),"cost":\#(cost),"unknownCost":\#(unknown)}"#
    }

    @Test("should split missing from extra, the most expensive first")
    func split() throws {
        let report = try report([product("a", -1, -10), product("b", 2, 5), product("c", -4, -70.5), product("d", 1, 9)].joined(separator: ","))
        #expect(report.missing.map(\.productId) == ["c", "a"])
        #expect(report.extra.map(\.productId) == ["d", "b"])
        #expect(report.missing[0].unitsText == "−4 uds" && report.extra[0].unitsText == "+1 ud")
        #expect(report.missing[0].costText == "−$70.50" && report.extra[0].costText == "+$9.00")
    }

    @Test("given a product recounted at another cost, should list it apart, since it's in the net cost")
    func sameUnits() throws {
        let report = try report([product("a", 0, -30), product("b", 0, 12.5), product("c", 0, 0.001), product("d", -1, -5)].joined(separator: ","))
        #expect(report.sameUnits.map(\.productId) == ["a", "b"])
        #expect(report.sameUnits.map(\.costText) == ["−$30.00", "+$12.50"])
        #expect(report.sameUnits[0].unitsText == "0 uds")
        #expect(report.missing.map(\.productId) == ["d"] && report.extra.isEmpty)
    }

    @Test("given a count that ended though the answer was lost, should say with which option")
    func endedMeanwhile() throws {
        let ended = try report(open: false, choice: "false")
        #expect(ended.endedText(chosen: false) == "El conteo sí terminó, con la opción que elegiste.")
        #expect(ended.endedText(chosen: true) == "El conteo ya terminó con la otra opción. Guarda para cambiarla.")
        #expect(try report().endedText(chosen: true) == nil)
    }

    @Test("given a product without a cost, should say so instead of $0")
    func unknownCost() throws {
        #expect(try report(product("a", -1, 0, unknown: true)).missing[0].costText == "Sin costo")
        #expect(try report(unknown: 1).notes == ["1 producto sin costo: la diferencia real puede ser mayor."])
        #expect(try report(complete: false, unknown: 2).notes == [
            "2 productos sin costo: la diferencia real puede ser mayor.",
            "Este conteo empezó antes del cambio: puede faltar algún producto contado más de una vez.",
        ])
        #expect(try report().notes.isEmpty)
    }

    @Test("should say what counting it in the profit does, and in which month")
    func effect() throws {
        let now = try #require(LocalDay.date(from: "2026-12-24", timeZone: mexico))
        #expect(try report(net: 70.5).profitText(now: now, timeZone: mexico) == "Baja $70.50 la utilidad de diciembre 2026.")
        #expect(try report(net: -20).profitText(now: now, timeZone: mexico) == "Sube $20.00 la utilidad de diciembre 2026.")
        #expect(try report(net: 0).profitText(now: now, timeZone: mexico) == "La utilidad no cambia: las diferencias suman $0.")
        // Ended Dec 31 at 9 p.m. in Mexico City, already January in UTC.
        #expect(try report(net: 70.5, open: false, choice: "true").profitText(now: now, timeZone: mexico) == "Baja $70.50 la utilidad de diciembre 2026.")
    }

    @Test("should preselect nothing while the count is open, and the current choice after")
    func choice() throws {
        #expect(try report().choice == nil)
        #expect(try report(open: false, choice: "true").choice == true)
        #expect(try report(open: false, choice: "false").choice == false)
        // Can only correct the stock: there's nothing to choose.
        #expect(try report(can: false).choice == false)
        #expect(StockCountReport.canSave(chosen: nil, current: nil) == false)
        #expect(StockCountReport.canSave(chosen: false, current: nil))
        #expect(StockCountReport.canSave(chosen: true, current: true) == false)
    }

    @Test("given an old count without the list of not counted, should not say there were none")
    func uncounted() throws {
        #expect(try report(uncounted: "null").uncountedText == nil)
        #expect(try report().uncountedText == "Todo contado")
        #expect(try report(uncounted: #"[{"productId":"a","name":"A","units":3,"value":12.5}]"#).uncountedText == "1 producto sin contar · $12.50")
    }

    @Test("should list the past counts without the open one, each with its choice")
    func past() throws {
        func count(_ id: String, _ end: Date?, _ affects: Bool?) -> StockCountSummary {
            StockCountSummary(id: id, startedAt: Date(timeIntervalSince1970: 0), endedAt: end, countedProducts: 1, affectsProfit: affects)
        }
        let end = Date(timeIntervalSince1970: 86_400 * 30)
        let past = StockCountSummary.past([count("a", nil, nil), count("b", end, true), count("c", end, nil)])
        #expect(past.map(\.id) == ["b", "c"])
        #expect(past.map(\.detail) == ["1 producto contado · Contado en la utilidad", "1 producto contado · Solo existencias"])
    }
}
