import Foundation
import Testing
@testable import FarmaciaKit

struct ReceivingCostFixTests {
    @Test("given a manager, should not offer Corregir costo; given the owner, should", arguments: [(false, false), (true, true)])
    func ownerOnly(isOwner: Bool, offered: Bool) {
        #expect(ReceivingCostFix.canFix(isOwner: isOwner) == offered)
    }

    @Test("given what the cents field holds, should be the exact cost, not a binary-float approximation",
          arguments: [(26.71, "26.71"), (0.1, "0.1"), (1408.9, "1408.9")])
    func readsCost(typed: Double, expected: String) {
        #expect(ReceivingCostFix.cost(typed: typed) == Decimal(string: expected))
    }

    @Test("given nothing typed, should be no cost")
    func noCost() { #expect(ReceivingCostFix.cost(typed: nil) == nil) }

    @Test("given a higher cost, should show the difference, the receiving's value and no warning")
    func higher() throws {
        let change = try #require(ReceivingCostFix.Change(oldCost: "152.5600", newCost: Decimal(string: "158")!, quantity: 5))
        #expect(change.isIncrease)
        #expect(change.differenceText == "▲ $5.44")
        #expect(change.totalText == "$762.80 → $790.00")
        #expect(change.jumpText == nil)
    }

    @Test("given more than 30% away, should ask to check the decimals")
    func bigJump() throws {
        let lower = try #require(ReceivingCostFix.Change(oldCost: "155.10", newCost: 50, quantity: 1))
        #expect(!lower.isIncrease)
        #expect(lower.differenceText == "▼ $105.10")
        #expect(lower.jumpText == "Es 68% menos que lo registrado")
        #expect(ReceivingCostFix.Change(oldCost: "10", newCost: 14, quantity: 1)?.jumpText == "Es 40% más que lo registrado")
        #expect(ReceivingCostFix.Change(oldCost: "10", newCost: 13, quantity: 1)?.jumpText == nil)
    }

    @Test("given a recorded cost of 0, should not divide by it; the same cost is no change")
    func edges() {
        #expect(ReceivingCostFix.Change(oldCost: "0", newCost: 13, quantity: 1)?.jumpText == nil)
        #expect(ReceivingCostFix.Change(oldCost: "13.0000", newCost: 13, quantity: 1) == nil)
    }

    @Test("given a new cost that differs from the receiving's, should allow saving; the same cost or none, should not")
    func canSave() {
        #expect(ReceivingCostFix.canSave(newCost: Decimal(string: "26.71"), oldCost: "30.0000"))
        #expect(ReceivingCostFix.canSave(newCost: 0, oldCost: "30"))
        #expect(!ReceivingCostFix.canSave(newCost: 30, oldCost: "30.0000"))
        #expect(!ReceivingCostFix.canSave(newCost: nil, oldCost: "30"))
    }

    @Test("given 26.71, should send {\"unitCost\":26.71} exactly, not a binary-float approximation")
    func body() throws {
        let data = try JSONEncoder().encode(ReceivingCostFix.Request(unitCost: Decimal(string: "26.71")!))
        #expect(String(decoding: data, as: UTF8.self) == #"{"unitCost":26.71}"#)
    }

    @Test("given old 30 and new 26.71, should show both side by side")
    func comparison() {
        #expect(ReceivingCostFix.comparison(oldCost: "30.0000", newCost: Decimal(string: "26.71")!) == "$30.00 → $26.71")
    }

    @Test("given a 409 refusal, should show the API's message as-is")
    func conflictMessage() throws {
        let message = "No se puede corregir el costo: ya se transfirieron unidades de esta recepción"
        let body = try JSONSerialization.data(withJSONObject: ["statusCode": 409, "message": message])
        let error = try #require(NetworkError.from(statusCode: 409, body: body))
        #expect(SaveOutcome(error: error, fallback: ReceivingCostFix.failure) == .failed(message))
    }

    @Test("given a dropped connection, should fail rather than queue: a late replay could recost after other changes")
    func notQueuedOffline() {
        #expect(!OfflineReplay.isReplaySafe(method: "POST", path: "/inventory/receive/r1/cost"))
    }

    private func preview(sales: String = #"{"units":0,"salesCount":0,"costDelta":0}"#, adjustments: String = #"{"units":0,"count":0,"costDelta":0}"#,
                         supplier: String = "null", product: String = #"{"sellingPrice":null,"oldCost":null,"newCost":null}"#, blocked: String = "null") throws -> ReceivingCostFix.Preview {
        let json = #"{"receiving":{"quantity":10,"oldUnitCost":30,"newUnitCost":26.71,"oldTotal":300,"newTotal":267.1},"sales":\#(sales),"adjustments":\#(adjustments),"supplier":\#(supplier),"product":\#(product),"blocked":\#(blocked)}"#
        return try JSONDecoder().decode(ReceivingCostFix.Preview.self, from: Data(json.utf8))
    }

    @Test("given a preview, should list sales, losses, the supplier's cost and the margin")
    func previewLines() throws {
        let all = try preview(sales: #"{"units":6,"salesCount":4,"costDelta":-19.74}"#, adjustments: #"{"units":1,"count":1,"costDelta":3.29}"#,
                              supplier: #"{"id":"s","name":"Moscoso","oldCost":30,"newCost":26.71,"changes":true}"#, product: #"{"sellingPrice":50,"oldCost":30,"newCost":25}"#)
        #expect(all.lines == [
            .init(title: "Ventas ya hechas", detail: "6 uds vendidas · la ganancia sube $19.74", value: "−$19.74"),
            .init(title: "Mermas y ajustes", detail: "1 ud", value: "+$3.29"),
            .init(title: "Costo actual de Moscoso", detail: "es su recepción más reciente", value: "$30.00 → $26.71"),
            .init(title: "Margen del producto", detail: "con el precio de $50.00", value: "40% → 50%"),
        ])
        #expect(all.refusal == nil)
        #expect(try preview(sales: #"{"units":1,"salesCount":1,"costDelta":5}"#).lines == [.init(title: "Ventas ya hechas", detail: "1 ud vendida · la ganancia baja $5.00", value: "+$5.00")])
    }

    @Test("given nothing sold, no supplier and no stock, should list nothing")
    func previewEmpty() throws {
        #expect(try preview().lines.isEmpty)
        #expect(try preview(product: #"{"sellingPrice":50,"oldCost":30,"newCost":30}"#).lines.isEmpty)
    }

    @Test("given a later receiving, should say the supplier's cost stays; with none on file, should show only the new one")
    func previewSupplier() throws {
        #expect(try preview(supplier: #"{"id":"s","name":"Moscoso","oldCost":28,"newCost":28,"changes":false}"#).lines == [
            .init(title: "Costo actual de Moscoso", detail: "no cambia · hay una recepción más reciente", value: "—")])
        #expect(try preview(supplier: #"{"id":"s","name":"Moscoso","oldCost":null,"newCost":26.71,"changes":true}"#).lines.map(\.value) == ["$26.71"])
    }

    @Test("given a correction the server would refuse, should give its message")
    func previewBlocked() throws {
        #expect(try preview(blocked: #"{"code":"RECEIVING_COST_LOCKED","message":"No se puede corregir"}"#).refusal == "No se puede corregir")
    }
}
