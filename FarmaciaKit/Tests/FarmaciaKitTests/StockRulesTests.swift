import Foundation
import Testing
@testable import FarmaciaKit

struct StockRulesTests {
    private func rules(_ extra: String = #""receivingLocationId":null,"suppliesLocationIds":[],"receivingReviewed":null"#, coverDays: Int = 14) throws -> StockRules {
        try JSONDecoder().decode(StockRules.self, from: Data(#"{"locationId":"L","windowDays":90,"coverDays":\#(coverDays),"slowMaxUnits":2,"noSalesMinDays":180,"lowMarginPct":20,\#(extra)}"#.utf8))
    }

    @Test("given the server's settings, should read each rule")
    func reads() throws {
        let rules = try rules()
        #expect(StockRule.allCases.map { rules[$0] } == [14, 180, 90, 20])
        #expect(StockRule.lowMarginPct.text(20) == "20%")
        #expect(StockRule.coverDays.text(14) == "14")
    }

    @Test("given a tap, should move by the rule's step and stay within the server's limits")
    func steps() throws {
        var draft = StockRulesDraft(try rules())
        draft.step(.coverDays, up: true)
        draft.step(.noSalesMinDays, up: false)
        #expect(draft.value(.coverDays) == 15)
        #expect(draft.value(.noSalesMinDays) == 150)
        for _ in 0..<200 { StockRule.allCases.forEach { draft.step($0, up: false) } }
        #expect(StockRule.allCases.map(draft.value) == [1, 30, 28, 1])
        #expect(!draft.canStep(.coverDays, up: false) && draft.canStep(.coverDays, up: true))
        for _ in 0..<200 { StockRule.allCases.forEach { draft.step($0, up: true) } }
        #expect(StockRule.allCases.map(draft.value) == [120, 730, 365, 60])
    }

    @Test("given a way back from a limit, should stop at the saved value")
    func backToSaved() throws {
        var draft = StockRulesDraft(try rules())
        for _ in 0..<20 { draft.step(.windowDays, up: false) }
        #expect(draft.value(.windowDays) == 28)
        for _ in 0..<9 { draft.step(.windowDays, up: true) }
        #expect(draft.value(.windowDays) == 90)
        #expect(!draft.hasChanges)
    }

    @Test("given changes, should send only the rules that changed")
    func body() throws {
        var draft = StockRulesDraft(try rules())
        #expect(!draft.hasChanges)
        draft.step(.coverDays, up: true)
        draft.step(.windowDays, up: true)
        draft.step(.windowDays, up: false)
        #expect(draft.hasChanges)
        #expect(draft.changes == ["coverDays": 15])
        draft.discard()
        #expect(draft.value(.coverDays) == 14 && !draft.hasChanges)
    }

    @Test("given fresh rules while editing, should keep the edits on top of them")
    func refresh() throws {
        var draft = StockRulesDraft(try rules())
        draft.step(.coverDays, up: true)
        draft.refresh(try rules(#""receivingLocationId":null,"suppliesLocationIds":[],"receivingReviewed":{"at":"2026-12-25T18:00:00.000Z","by":null}"#))
        #expect(draft.saved.receivingReviewed != nil)
        #expect(draft.changes == ["coverDays": 15])
    }

    @Test("given a rule put back as it was, fresh rules shouldn't turn it into a change")
    func refreshPutBack() throws {
        var draft = StockRulesDraft(try rules())
        draft.step(.coverDays, up: true)
        draft.step(.coverDays, up: false)
        draft.refresh(try rules(coverDays: 20))
        #expect(draft.value(.coverDays) == 20 && !draft.hasChanges)
    }

    @Test("given a change, should say what it was and what it does", arguments: [
        (StockRule.coverDays, true, "Antes 14 días. Con 15 días se pide y se traspasa más de cada producto, y alertan antes. Más dinero en anaquel."),
        (.coverDays, false, "Antes 14 días. Con 13 días se pide menos y alertan más tarde. Riesgo de quedarse sin."),
        (.noSalesMinDays, false, "Antes 180 días. Con 150 días habrá más sugerencias para pausar."),
        (.windowDays, true, "Antes 90 días. Más largo: más estable, pero tarda en notar cambios de temporada."),
        (.lowMarginPct, true, "Antes 20%. Con 21% se marcan más productos como margen bajo."),
    ])
    func effect(rule: StockRule, up: Bool, text: String) throws {
        var draft = StockRulesDraft(try rules())
        #expect(draft.effect(rule) == nil)
        draft.step(rule, up: up)
        #expect(draft.effect(rule) == text)
    }

    @Test("given who receives, a manager should read it for their store")
    func receiving() throws {
        #expect(try rules().receivingTitle(storeName: "Oriente") == "Cada sucursal compra lo suyo")
        #expect(try rules(#""receivingLocationId":null,"suppliesLocationIds":["X"],"receivingReviewed":null"#).receivingTitle(storeName: "Oriente")
                == "Oriente recibe para las dos")
        #expect(try rules(#""receivingLocationId":"X","suppliesLocationIds":[],"receivingReviewed":null"#).receivingTitle(storeName: "Oriente")
                == "Otra sucursal recibe para Oriente")
    }

    @Test("given a review mark, should read who confirmed it; without one, it's still pending")
    func reviewed() throws {
        #expect(try rules().receivingReviewed == nil)
        let marked = try rules(#""receivingLocationId":null,"suppliesLocationIds":[],"receivingReviewed":{"at":"2026-12-20T18:00:00.000Z","by":{"id":"e","name":"Fredy"}}"#)
        #expect(marked.receivingReviewed?.by?.name == "Fredy")
    }
}
