import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Traspasar: expiry of every listed product")
struct TransferPositionTests {
    private func position(sellable: Int = 10, expired: Int = 0, days: Int? = nil, first: Int = 0, rate: Double? = nil) throws -> TransferPosition {
        let destination = rate.map { #"{"sellable":1,"expired":0,"inTransit":0,"ratePerWeek":\#($0)}"# } ?? "null"
        let json = #"{"sellable":\#(sellable),"expired":\#(expired),"firstLotDaysToExpiry":\#(days.map(String.init) ?? "null"),"firstLotQuantity":\#(first),"destination":\#(destination)}"#
        return try JSONDecoder().decode(TransferPosition.self, from: Data(json.utf8))
    }

    private func suggestion(_ id: String, blocked: Bool) throws -> TransferSuggestion {
        let extra = blocked ? #","firstLotDaysToExpiry":-3,"blocked":{"reason":"EXPIRED_FIRST","expiredUnits":3}"# : ""
        let json = #"{"product":{"id":"\#(id)","name":"\#(id)"},"toLocationId":"l","suggested":2,"destSellable":1,"destExpired":0,"destRatePerWeek":3,"originSellable":10,"originAfter":8\#(extra)}"#
        return try JSONDecoder().decode(TransferSuggestion.self, from: Data(json.utf8))
    }

    private func draft(_ id: String = "a", _ quantity: Int = 2) -> TransferDraft {
        var draft = TransferDraft()
        draft.set(productId: id, name: id.uppercased(), available: 20, quantity: quantity)
        return draft
    }

    private func picks(_ position: TransferPosition) -> TransferPicks {
        var picks = TransferPicks()
        picks.positions = ["a": position]
        return picks
    }

    @Test("given a product that isn't a suggestion with an expired first lot, should leave it out of the send")
    func blocked() throws {
        let picks = try picks(position(expired: 4, days: 0, first: 4))
        #expect(picks.blockedIds(in: draft()) == ["a"])
        #expect(picks.expiredUnits(productId: "a") == 4)
        #expect(picks.note(for: draft().lines[0], store: "Oriente", now: december)
            == .init(text: "Hay 4 uds vencidas aquí y saldrían primero. Regístralas como merma para poder enviarlo.", tone: .critical))
    }

    @Test("given a write-off since the suggestions loaded, the position should win")
    func fresher() throws {
        var picks = TransferPicks(rows: [try suggestion("a", blocked: true)])
        #expect(picks.blockedIds(in: draft()) == ["a"])
        picks.positions = ["a": try position()]
        #expect(picks.blockedIds(in: draft()).isEmpty && picks.expiredUnits(productId: "a") == 0)
        #expect(picks.note(for: draft().lines[0], store: "Oriente", now: december)?.tone != .critical)
        #expect(picks.expiryWarning(in: draft()) == nil)
    }

    @Test("given an expired lot after the first, should send what the first covers and warn past it")
    func laterLot() throws {
        let picks = try picks(position(expired: 3, days: 200, first: 5))
        #expect(picks.blockedIds(in: draft("a", 9)).isEmpty)
        #expect(picks.expiredUnits(productId: "a") == 0)
        #expect(picks.note(for: draft("a", 5).lines[0], store: "Oriente", now: december) == nil)
        #expect(picks.note(for: draft("a", 6).lines[0], store: "Oriente", now: december)
            == .init(text: "Hay 3 uds vencidas en otro lote. Más de 5 pueden no enviarse hasta que las registres como merma.", tone: .caution))
    }

    @Test("should warn about a lot that expires soon, and more if the other store won't sell it in time")
    func soon() throws {
        let slow = try picks(position(days: 14, first: 8, rate: 2))
        #expect(slow.note(for: draft("a", 4).lines[0], store: "Oriente", now: december) == .init(text: "Salen de un lote que vence en enero.", tone: .caution))
        #expect(slow.note(for: draft("a", 6).lines[0], store: "Oriente", now: december)
            == .init(text: "Con 6, 2 podrían vencer en Oriente antes de venderse (vencen en enero).", tone: .critical))
        // Only the first lot's units are at risk.
        #expect(try picks(position(days: 14, first: 5, rate: 2)).note(for: draft("a", 20).lines[0], store: "Oriente", now: december)?.text.hasPrefix("Con 20, 1 podría vencer") == true)
        #expect(slow.expiryWarning(in: draft()) == "1 sale de un lote por vencer.")
        #expect(try picks(position(days: 91, first: 8)).expiryWarning(in: draft()) == nil)
        #expect(try picks(position(days: 91, first: 8)).note(for: draft().lines[0], store: "Oriente", now: december) == nil)
    }

    @Test("given products without a date, should say it once in the confirmation: most of the stock has none")
    func undated() throws {
        let undated = try picks(position(first: 8))
        #expect(undated.note(for: draft().lines[0], store: "Oriente", now: december) == nil)
        #expect(undated.sendNotes(in: draft(), from: "Lolita", to: "Oriente", receiveOnSend: true).map(\.text)
            == ["1 producto sin caducidad registrada: viaja sin fecha.", "Salen de Lolita y entran a Oriente en cuanto envíes."])
        #expect(try picks(position(days: 200, first: 8)).sendNotes(in: draft(), from: "Lolita", to: "Oriente", receiveOnSend: true).count == 1)
    }

    @Test("should ask for the listed products, and for nothing with an empty list")
    func request() {
        #expect(draft().positionsRequest(toLocationId: "l") == TransferPositionsRequest(toLocationId: "l", productIds: ["a"]))
        #expect(TransferDraft().positionsRequest(toLocationId: "l") == nil)
    }
}

private let december = ISO8601DateFormatter().date(from: "2026-12-20T18:00:00Z")!
