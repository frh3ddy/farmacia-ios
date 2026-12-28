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
        #expect(plain.note(quantity: 6, store: "Lolita", now: december) == nil)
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
        #expect(soon.note(quantity: 6, store: "Lolita", now: december) == .init(text: "Salen del lote que vence en enero. Lolita vende ~3/sem: alcanza a venderlas a tiempo.", tone: .caution))
        let cut = try row(#","firstLotDaysToExpiry":21,"originalSuggested":14"#, suggested: 9, rate: 3)
        #expect(cut.note(quantity: 9, store: "Lolita", now: december)?.text == "Enviamos 9 en lugar de 14: las que salen primero vencen en enero y Lolita vende ~3/sem.")
    }

    @Test("given more than sells before the lot expires, should warn without blocking")
    func edited() throws {
        let soon = try row(#","firstLotDaysToExpiry":21"#, suggested: 6, rate: 3)
        #expect(soon.note(quantity: 11, store: "Lolita", now: december) == .init(text: "Con 11, 2 podrían vencer en Lolita antes de venderse (vencen en enero).", tone: .critical))
        #expect(soon.note(quantity: 10, store: "Lolita", now: december)?.text.contains("1 podría vencer") == true)
        #expect(soon.note(quantity: 9, store: "Lolita", now: december)?.tone == .caution)
        #expect(try row().note(quantity: 40, store: "Lolita", now: december) == nil)
    }

    @Test("given expired units there, should say they aren't counted")
    func expiredThere() throws {
        let there = try row(dest: 3, destExpired: 4)
        #expect(there.facts(quantity: 6, store: "Lolita").hasPrefix("Lolita tiene 3 vendibles"))
        #expect(there.note(quantity: 6, store: "Lolita", now: december) == .init(text: "Lolita tiene 7, pero 4 están vencidas: contamos 3. Que las registre como merma.", tone: .caution))
        #expect(try row(dest: 3, destExpired: 1).note(quantity: 6, store: "Lolita", now: december)?.text == "Lolita tiene 4, pero 1 está vencida: contamos 3. Que la registre como merma.")
    }

    @Test("given an expired first lot here, should block it until the loss is recorded")
    func blocked() throws {
        let stuck = try row(#","firstLotDaysToExpiry":-30,"blocked":{"reason":"EXPIRED_FIRST","expiredUnits":3}"#, origin: 10)
        #expect(stuck.isBlocked && stuck.expiredUnits == 3)
        #expect(stuck.facts(quantity: 6, store: "Lolita") == "Lolita tiene 2 · vende ~5/sem · aquí: 10 vendibles y 3 vencidas")
        #expect(stuck.note(quantity: 6, store: "Lolita", now: december) == .init(text: "Hay 3 uds vencidas aquí y saldrían primero. Regístralas como merma y la sugerencia vuelve sola.", tone: .critical))
        #expect(try !row().isBlocked)
    }
}

@Suite("Para traspasar: lo elegido")
struct TransferPicksTests {
    private func row(_ id: String, _ suggested: Int, after: Int = 10, _ extra: String = "", destExpired: Int = 0) throws -> TransferSuggestion {
        let json = #"{"product":{"id":"\#(id)","name":"Producto \#(id)"},"toLocationId":"l","suggested":\#(suggested),"destSellable":1,"destExpired":\#(destExpired),"destRatePerWeek":3,"originSellable":\#(after + suggested),"originAfter":\#(after)\#(extra)}"#
        return try JSONDecoder().decode(TransferSuggestion.self, from: Data(json.utf8))
    }
    private let expired = #","firstLotDaysToExpiry":-3,"blocked":{"reason":"EXPIRED_FIRST","expiredUnits":3}"#
    private func skip(_ name: String, _ reason: String) throws -> TransferSkip {
        try JSONDecoder().decode(TransferSkip.self, from: Data(#"{"product":{"id":"\#(name)","name":"\#(name)"},"toLocationId":null,"reason":"\#(reason)"}"#.utf8))
    }

    @Test("given suggestions, should start with all that can be sent chosen")
    func start() throws {
        let picks = TransferPicks(rows: [try row("a", 8), try row("b", 3), try row("c", 2, expired)])
        #expect(picks.picked.map(\.product.id) == ["a", "b"])
        #expect(picks.countText == "2 de 3")
        #expect(picks.totalText == "11 uds · 2 productos")
        #expect(picks.buttonTitle == "Agregar 2 al traspaso")
    }

    @Test("given an unchecked or a zero, should leave it out; quantities stay within what's here")
    func edit() throws {
        let a = try row("a", 8), b = try row("b", 3), stuck = try row("c", 2, expired)
        var picks = TransferPicks(rows: [a, b, stuck])
        picks.toggle(a)
        #expect(picks.totalText == "3 uds · 1 producto")
        picks.setQuantity(0, of: b)
        #expect(picks.picked.isEmpty && picks.totalText == "Nada elegido" && picks.buttonTitle == "Elige qué enviar")
        picks.setQuantity(99, of: b)
        #expect(picks.quantity(b) == 13 && picks.isOn(b))
        picks.setQuantity(-1, of: b)
        #expect(picks.quantity(b) == 0)
        picks.toggle(stuck)
        #expect(!picks.isOn(stuck))
    }

    @Test("given a zero checked again, should go back to the suggestion")
    func checkZero() throws {
        let a = try row("a", 8)
        var picks = TransferPicks(rows: [a])
        picks.setQuantity(0, of: a)
        picks.toggle(a)
        #expect(picks.isOn(a) && picks.quantity(a) == 8)
    }

    @Test("given a reload, should keep what was edited, within the new stock")
    func reload() throws {
        let a = try row("a", 8)
        var picks = TransferPicks(rows: [a, try row("b", 3)])
        picks.setQuantity(12, of: a)
        picks.rows = [try row("a", 4, after: 5)]
        #expect(picks.totalText == "9 uds · 1 producto")
    }

    @Test("should say what to check before sending")
    func warning() throws {
        let picks = TransferPicks(rows: [try row("a", 8), try row("b", 3, #","firstLotDaysToExpiry":20"#), try row("c", 2, expired), try row("d", 1, destExpired: 4)])
        #expect(picks.warning(store: "Lolita") == "1 producto tiene vencidas que saldrían primero · 1 sale de un lote por vencer · Lolita tiene vencidas en 1 producto.")
        #expect(TransferPicks(rows: [try row("a", 8)]).warning(store: "Lolita") == nil)
    }

    @Test("given products not suggested, should name a few per reason and count the rest")
    func skipped() throws {
        let few = TransferPicks(skipped: [try skip("Esponja", "PAUSED_AT_DESTINATION"), try skip("Suero", "NO_STATS_AT_DESTINATION"), try skip("Agua", "SOLD_AT_ONE_STORE"), try skip("X", "NEW_REASON")])
        #expect(few.skippedText(store: "Lolita") == "Pausados en Lolita: Esponja.\nSin historial de ventas en Lolita todavía: Suero.\nSolo se venden en una sucursal: Agua.\nPor otra razón: X.")
        let many = TransferPicks(skipped: try ["A", "B", "C", "D", "E"].map { try skip($0, "DISCONTINUED") })
        #expect(many.skippedText(store: "Lolita") == "Descontinuados: A, B, C y 2 más.")
        #expect(TransferPicks().skippedText(store: "Lolita") == nil)
    }

    @Test("given a saved list, should put what's chosen on top without doubling a product")
    func add() throws {
        var draft = TransferDraft()
        draft.set(productId: "z", name: "Z", available: 5, quantity: 1)
        draft.set(productId: "b", name: "B", available: 13, quantity: 9)
        TransferPicks(rows: [try row("a", 8), try row("b", 3), try row("c", 2, expired)]).add(to: &draft)
        #expect(draft.lines.map(\.productId) == ["a", "b", "z"])
        #expect(draft.lines.map(\.quantity) == [8, 3, 1])
        #expect(draft.lines[0].available == 18)
    }

    @Test("given a product already in the list, should start from its quantity and leave its line alone unless it's changed")
    func addKeepsEdits() throws {
        var draft = TransferDraft()
        draft.set(productId: "b", name: "B", available: 13, quantity: 2, imageUrl: "b.jpg")
        draft.markMayHaveSent()
        let before = draft
        var picks = TransferPicks(rows: [try row("b", 3)])
        picks.start(from: draft)
        #expect(picks.quantity(picks.rows[0]) == 2)
        picks.add(to: &draft)
        #expect(draft == before)
        picks.setQuantity(4, of: picks.rows[0])
        picks.add(to: &draft)
        #expect(draft.lines.map(\.quantity) == [4] && draft.lines[0].imageUrl == "b.jpg")
    }

    @Test("given a listed product whose first lot is expired, should leave it out of the send and say so")
    func sendNotes() throws {
        var draft = TransferDraft()
        for id in ["a", "c", "z"] { draft.set(productId: id, name: id.uppercased(), available: 18, quantity: 2) }
        let picks = TransferPicks(rows: [try row("a", 8), try row("c", 2, expired)])
        #expect(picks.blockedIds(in: draft) == ["c"])
        #expect(draft.without(["c"]).lines.map(\.productId) == ["z", "a"])
        #expect(draft.without(["c"]).clientRequestId == draft.clientRequestId)
        let notes = picks.sendNotes(in: draft, from: "Oriente", to: "Farmacia Lolita", receiveOnSend: true)
        #expect(notes.first == .init(text: "C se queda en la lista hasta que registres la merma.", tone: .critical))
        #expect(notes.last == .init(text: "Salen de Oriente y entran a Farmacia Lolita en cuanto envíes.", tone: .neutral))
        #expect(TransferPicks().sendNotes(in: draft, from: "Oriente", to: "Farmacia Lolita", receiveOnSend: false)
            == [.init(text: "Quedan en camino hasta que Farmacia Lolita confirme lo que llegó.", tone: .neutral)])
        #expect(picks.expiryWarning(in: draft)?.hasPrefix("C tiene vencidas que saldrían primero: no se envía") == true)
        #expect(TransferPicks().expiryWarning(in: draft) == nil)
    }

    @Test("given the list on screen, should count only the suggestions not in it")
    func link() throws {
        let picks = TransferPicks(rows: [try row("a", 8), try row("b", 3), try row("c", 2, expired)])
        #expect(picks.linkText(in: TransferDraft()) == "2 productos sugeridos · 11 uds · Revisar")
        var draft = TransferDraft()
        draft.set(productId: "a", name: "A", available: 18, quantity: 2)
        #expect(picks.linkText(in: draft) == "1 sugerencia más sin agregar · Revisar")
        draft.set(productId: "b", name: "B", available: 18, quantity: 2)
        #expect(picks.linkText(in: draft) == "Ya están en la lista")
        #expect(TransferPicks().linkText(in: draft) == "Nada que sugerir por ahora")
    }

    @Test("given a listed product that was suggested, should give its expiry note for the listed quantity")
    func lineNote() throws {
        let picks = TransferPicks(rows: [try row("b", 3, #","firstLotDaysToExpiry":20"#)])
        var draft = TransferDraft()
        draft.set(productId: "b", name: "B", available: 13, quantity: 13)
        draft.set(productId: "z", name: "Z", available: 13, quantity: 1)
        #expect(picks.note(for: draft.lines[1], store: "Lolita", now: december)?.tone == .critical)
        #expect(picks.note(for: draft.lines[0], store: "Lolita", now: december) == nil)
    }

    @Test("should say what stays here, and what Enviar sends")
    func listText() {
        var draft = TransferDraft()
        #expect(draft.sendTitle(store: "Lolita") == "Enviar")
        draft.set(productId: "a", name: "A", available: 11, quantity: 1)
        #expect(draft.lines[0].facts == "Hay 11 aquí · quedan 10")
        #expect(draft.sendTitle(store: "Lolita") == "Enviar 1 ud a Lolita")
        #expect(draft.sendTitle(store: nil) == "Enviar 1 ud")
        draft.setQuantity(12, for: "a")
        #expect(draft.lines[0].facts == "Hay 11 aquí")
        #expect(draft.sendTitle(store: "Lolita") == "Enviar 12 uds a Lolita")
        draft.set(productId: "a", name: "A", available: 0, quantity: 1)
        #expect(draft.lines[0].facts == "Sin existencias aquí")
    }

    @Test("given minus at 1, should take the product off the list")
    func minus() {
        var draft = TransferDraft()
        draft.set(productId: "a", name: "A", available: 11, quantity: 2)
        draft.step(to: 1, for: "a")
        #expect(draft.lines[0].quantity == 1)
        draft.step(to: 0, for: "a")
        #expect(draft.lines.isEmpty)
    }
}

private let december = ISO8601DateFormatter().date(from: "2026-12-20T18:00:00Z")!
