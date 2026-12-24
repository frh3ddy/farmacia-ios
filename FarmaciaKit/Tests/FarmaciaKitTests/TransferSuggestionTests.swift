import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Para traspasar")
struct TransferSuggestionTests {
    private func row(_ extra: String = "", suggested: Int = 6, dest: Int = 2, destExpired: Int = 0, rate: Double = 5, origin: Int = 41, after: Int = 35) throws -> TransferSuggestion {
        let json = #"{"product":{"id":"p","name":"Omeprazol"},"toLocationId":"l","suggested":\#(suggested),"destSellable":\#(dest),"destExpired":\#(destExpired),"destRatePerWeek":\#(rate),"originSellable":\#(origin),"originAfter":\#(after)\#(extra)}"#
        return try JSONDecoder().decode(TransferSuggestion.self, from: Data(json.utf8))
    }

    @Test("given a plain suggestion, should say what the store has and sells, and what stays here")
    func facts() throws {
        let plain = try row()
        #expect(plain.facts(quantity: 6, store: "Lolita") == "Lolita tiene 2 · vende ~5/sem · aquí quedan 35")
        #expect(plain.facts(quantity: 8, store: "Lolita") == "Lolita tiene 2 · vende ~5/sem · aquí quedan 33")
        #expect(plain.note(quantity: 6, store: "Lolita") == nil)
        #expect(plain.maxQuantity == 41)
        #expect(try row(rate: 0.5).facts(quantity: 6, store: "Lolita").contains("vende <1/sem"))
    }

    @Test("given the same product suggested to another store first, should leave those units out")
    func sharedOrigin() throws {
        let second = try row(suggested: 5, origin: 41, after: 30)
        #expect(second.maxQuantity == 35)
        #expect(second.facts(quantity: 5, store: "Centro").hasSuffix("aquí quedan 30"))
    }

    @Test("given a first lot about to expire, should say it sells in time, or that it was cut")
    func expiring() throws {
        let soon = try row(#","firstLotDaysToExpiry":21"#, suggested: 6, rate: 3)
        #expect(soon.note(quantity: 6, store: "Lolita") == .init(text: "Salen del lote que vence en 21 d. Lolita vende ~3/sem: alcanza a venderlas a tiempo.", tone: .caution))
        let cut = try row(#","firstLotDaysToExpiry":21,"originalSuggested":14"#, suggested: 9, rate: 3)
        #expect(cut.note(quantity: 9, store: "Lolita")?.text == "Enviamos 9 en lugar de 14: las que salen primero vencen en 21 d y Lolita vende ~3/sem.")
    }

    @Test("given more than sells before the lot expires, should warn without blocking")
    func edited() throws {
        let soon = try row(#","firstLotDaysToExpiry":21"#, suggested: 6, rate: 3)
        #expect(soon.note(quantity: 11, store: "Lolita") == .init(text: "Con 11, 2 podrían vencer en Lolita antes de venderse (vencen en 21 d).", tone: .critical))
        #expect(soon.note(quantity: 10, store: "Lolita")?.text.contains("1 podría vencer") == true)
        #expect(soon.note(quantity: 9, store: "Lolita")?.tone == .caution)
        #expect(try row().note(quantity: 40, store: "Lolita") == nil)
    }

    @Test("given expired units there, should say they aren't counted")
    func expiredThere() throws {
        let there = try row(dest: 3, destExpired: 4)
        #expect(there.facts(quantity: 6, store: "Lolita").hasPrefix("Lolita tiene 3 vendibles"))
        #expect(there.note(quantity: 6, store: "Lolita") == .init(text: "Lolita tiene 7, pero 4 están vencidas: contamos 3. Que las registre como merma.", tone: .caution))
        #expect(try row(dest: 3, destExpired: 1).note(quantity: 6, store: "Lolita")?.text == "Lolita tiene 4, pero 1 está vencida: contamos 3. Que la registre como merma.")
    }

    @Test("given an expired first lot here, should block it until the loss is recorded")
    func blocked() throws {
        let stuck = try row(#","firstLotDaysToExpiry":-30,"blocked":{"reason":"EXPIRED_FIRST","expiredUnits":3}"#, origin: 10)
        #expect(stuck.isBlocked && stuck.expiredUnits == 3)
        #expect(stuck.facts(quantity: 6, store: "Lolita") == "Lolita tiene 2 · vende ~5/sem · aquí: 10 vendibles y 3 vencidas")
        #expect(stuck.note(quantity: 6, store: "Lolita") == .init(text: "Hay 3 uds vencidas aquí y saldrían primero. Regístralas como merma y la sugerencia vuelve sola.", tone: .critical))
        #expect(try !row().isBlocked)
    }
}
