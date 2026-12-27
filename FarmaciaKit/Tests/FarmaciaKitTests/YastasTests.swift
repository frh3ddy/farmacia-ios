import Foundation
import Testing
@testable import FarmaciaKit

/// Yastás: the store's balance, withdrawals, transfers and the commissions it reports.
@Suite("Yastás")
struct YastasTests {
    private let mexico = TimeZone(identifier: "America/Mexico_City")!
    private let now = ISO8601DateFormatter().date(from: "2026-12-27T20:00:00Z")!

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }
    private func body(_ value: some Encodable) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
    }
    private func operation(_ id: String, _ direction: String, _ amount: String, at: String, by: String = "e1", ref: String = "null") throws -> YastasOperation {
        try decode(YastasOperation.self, """
        {"id":"\(id)","employeeId":"\(by)","direction":"\(direction)","faceAmount":"\(amount)","yastasReceiptRef":\(ref),"occurredAt":"\(at)"}
        """)
    }

    // MARK: Balance

    @Test("the balance says when it last moved; below zero it warns that a top-up may be missing")
    func balance() throws {
        let wallet = try decode(YastasWallet.self, #"{"locationId":"a","balance":"1250.5","updatedAt":"2026-12-27T19:05:00.000Z"}"#)
        #expect(wallet.balanceText == "$1,250.50")
        #expect(wallet.updatedText(now: now, timeZone: mexico) == "Último movimiento: hoy, 1:05 p.m.")
        #expect(wallet.warning == nil)
        let short = try decode(YastasWallet.self, #"{"balance":"-74084","updatedAt":"2026-12-20T19:05:00Z"}"#)
        #expect(short.balanceText == "-$74,084.00")
        #expect(short.updatedText(now: now, timeZone: mexico) == "Último movimiento: 20 dic, 1:05 p.m.")
        #expect(short.warning == "El saldo está en negativo: puede faltar una recarga que aquí todavía no se puede registrar. El saldo real es el del portal de Yastás.")
    }

    // MARK: Operations

    @Test("a charge lowers the balance and a withdrawal raises it, grouped by day with who did it")
    func operations() throws {
        let days = YastasOperations.days([
            try operation("1", "OUT", "500", at: "2026-12-27T19:05:00.000Z", ref: "\"A-12\""),
            try operation("2", "IN", "300.5", at: "2026-12-27T15:00:00.000Z", by: "e2"),
            try operation("3", "IN", "20", at: "2026-12-27T05:30:00.000Z"),
        ], names: ["e1": "Noemi"], now: now, timeZone: mexico)
        #expect(days.map(\.title) == ["Hoy · dom 27 dic", "Ayer · sáb 26 dic"])
        let rows = days.flatMap(\.rows)
        #expect(rows.map(\.title) == ["Retiro", "Cobro", "Cobro"])
        #expect(rows.map(\.amountText) == ["+$500.00", "−$300.50", "−$20.00"])
        #expect(rows.map(\.detail) == ["1:05 p.m. · Noemi · Ref. A-12", "9:00 a.m.", "11:30 p.m. · Noemi"])
    }

    @Test("a direction this version doesn't know still lists, without a sign")
    func unknownDirection() throws {
        let days = YastasOperations.days([try operation("1", "LOAD", "500", at: "2026-12-27T19:05:00.000Z")], names: [:], now: now, timeZone: mexico)
        #expect(days[0].rows[0].title == "Movimiento" && days[0].rows[0].amountText == "$500.00")
    }

    // MARK: Withdrawal

    @Test("a withdrawal needs an amount; the reference goes trimmed, or not at all")
    func withdrawal() throws {
        var draft = YastasWithdrawalDraft(locationId: "a")
        #expect(draft.request == nil)
        draft.amountText = "0"
        #expect(draft.request == nil)
        draft.amountText = "1,500.50"
        #expect(try body(#require(draft.request)) == ["locationId": "a", "faceAmount": 1500.5])
        draft.reference = " A-12 "
        #expect(try body(#require(draft.request)) == ["locationId": "a", "faceAmount": 1500.5, "yastasReceiptRef": "A-12"])
        #expect(draft.toast == "Retiro de $1,500.50 registrado.")
    }

    // MARK: Transfer

    @Test("a transfer needs a store and can't be more than the balance")
    func transfer() throws {
        var draft = YastasTransferDraft(fromLocationId: "a", balance: 1000, stores: [.init(id: "b", name: "Oriente"), .init(id: "c", name: "Centro")])
        draft.amountText = "250"
        #expect(draft.request == nil)
        draft.toLocationId = "b"
        #expect(try body(#require(draft.request)) == ["fromLocationId": "a", "toLocationId": "b", "amount": 250])
        #expect(draft.hint == "Quedan $750.00 aquí. Oriente lo recibe al momento.")
        #expect(draft.toast == "Transferimos $250.00 a Oriente.")
        draft.amountText = "1000.01"
        #expect(draft.request == nil && draft.isOverBalance)
        #expect(draft.hint == "Solo hay $1,000.00 de saldo aquí.")
    }

    @Test("with one other store it's already chosen; with nothing to send it says so")
    func transferDefaults() {
        let draft = YastasTransferDraft(fromLocationId: "a", balance: -5, stores: [.init(id: "b", name: "Oriente")])
        #expect(draft.toLocationId == "b")
        #expect(draft.hint == "No hay saldo para transferir.")
    }

    // MARK: Opening balance

    @Test("the opening balance needs an amount above zero, as in the API")
    func opening() throws {
        var draft = YastasOpeningDraft()
        #expect(draft.request == nil)
        draft.amountText = "8000"
        #expect(try body(#require(draft.request)) == ["amount": 8000])
    }

    // MARK: Commissions

    @Test("a commission counts in the days of its report, whatever the phone's time zone")
    func commission() throws {
        let day = try decode(YastasCommission.self, #"{"id":"s","periodStart":"2026-12-01T00:00:00.000Z","periodEnd":"2026-12-01T00:00:00.000Z","amountEarned":"85.4","status":"PROVISIONAL","notes":null}"#)
        #expect(day.periodText == "1 dic" && day.amountText == "$85.40" && !day.isConfirmed)
        let month = try decode(YastasCommission.self, #"{"id":"s","periodStart":"2026-12-01T00:00:00.000Z","periodEnd":"2026-12-15T00:00:00.000Z","amountEarned":"85.4","status":"CONFIRMED","notes":"Portal"}"#)
        #expect(month.periodText == "1 dic – 15 dic" && month.isConfirmed && month.notes == "Portal")
    }

    @Test("a new commission sends its days, and not one that ends before it starts or is still to come")
    func commissionDraft() throws {
        let today = StoreDay("2026-12-27")!
        var draft = YastasCommissionDraft(locationId: "a", today: today)
        #expect(draft.request == nil)
        draft.amountText = "85.40"
        draft.from = StoreDay("2026-12-01")!
        draft.to = StoreDay("2026-12-15")!
        draft.notes = " "
        #expect(try body(#require(draft.request)) == ["locationId": "a", "periodStart": "2026-12-01", "periodEnd": "2026-12-15", "amountEarned": 85.4])
        draft.to = StoreDay("2026-11-30")!
        #expect(draft.request == nil && draft.problem == "El fin del periodo no puede ser antes del inicio.")
        draft.to = StoreDay("2026-12-28")!
        #expect(draft.request == nil && draft.problem == "El periodo todavía no termina.")
    }

    @Test("confirming sends the status and when")
    func confirm() throws {
        #expect(try body(YastasConfirmation(now: now)) == ["status": "CONFIRMED", "reportedAt": "2026-12-27T20:00:00Z"])
    }

    // MARK: Errors

    @Test("when the answer is lost, says to check the list before repeating it")
    func lostAnswer() {
        let check = "No supimos si se guardó. Revisa el saldo y los movimientos antes de repetirlo."
        for error in [NetworkError.timeout, .networkUnavailable, .serverError(message: "x"), .noData, .unknown(URLError(.networkConnectionLost))] {
            #expect(YastasError.text(error) == check)
        }
        #expect(YastasError.text(NetworkError.httpError(statusCode: 400, message: "No hay saldo suficiente en la sucursal de origen")) == "No hay saldo suficiente en la sucursal de origen")
        #expect(YastasError.isMissingWallet(NetworkError.httpError(statusCode: 404, message: "No YastasWallet")))
        #expect(!YastasError.isMissingWallet(NetworkError.timeout))
    }

    @Test("a store without an opening balance is said in Spanish, not with the server's words")
    func missingWallet() {
        let error = NetworkError.httpError(statusCode: 404, message: "No YastasWallet for location b — run the opening-balance cutover first")
        let draft = YastasTransferDraft(fromLocationId: "a", balance: 10, stores: [.init(id: "b", name: "Oriente")])
        #expect(YastasError.text(error, notFound: draft.missingWalletText) == "Oriente todavía no tiene saldo inicial en Yastás. El dueño tiene que registrarlo primero.")
        #expect(YastasError.text(error) == "No se encontró. Actualiza la pantalla e intenta de nuevo.")
    }

    @Test("the app never sends one twice by itself, now or later from the offline queue")
    func neverRepeated() {
        for path in ["/yastas/operations/out", "/yastas/wallet-transfers", "/yastas/settlements"] {
            #expect(RetryPolicy.attempts(method: "POST", path: path) == 1)
            #expect(!OfflineReplay.isReplaySafe(method: "POST", path: path))
        }
    }

    @Test("Comisiones says how many wait to be confirmed")
    func pending() throws {
        let one = try decode(YastasCommission.self, #"{"id":"s","periodStart":"2026-12-01","periodEnd":"2026-12-01","amountEarned":"1","status":"PROVISIONAL"}"#)
        #expect(YastasCommission.pendingBadge([one]) == .init(text: "1 por confirmar", tone: .caution))
        #expect(YastasCommission.pendingBadge([]) == nil)
    }

    // MARK: Who

    @Test("everyone records withdrawals; transfers and commissions aren't for the cashier, the opening balance is the owner's")
    func access() {
        #expect([StaffRole.owner, .manager, .accountant, .cashier].map { YastasAccess(role: $0, storeCount: 2).canTransfer } == [true, true, true, false])
        #expect([StaffRole.owner, .manager, .accountant, .cashier].map { YastasAccess(role: $0, storeCount: 2).seesCommissions } == [true, true, true, false])
        #expect([StaffRole.owner, .manager, .accountant, .cashier].map { YastasAccess(role: $0, storeCount: 2).canSetOpening } == [true, false, false, false])
        #expect(!YastasAccess(role: .manager, storeCount: 1).canTransfer)
    }
}
