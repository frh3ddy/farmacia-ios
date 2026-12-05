import Foundation
import Testing
@testable import FarmaciaKit

/// Fusionar productos (S38 slice 4): the preview and result shapes from farmacia-ops
/// `product-merge.ts`, the sheet's lines, the toast, and the refusals.
struct MergeSummaryTests {
    /// GET /products/:id/merge-preview?into= as the API sends it.
    static let previewJSON = """
    {"success":true,"data":{
      "barcodes":[{"code":"7503003406099","becomes":"EXTRA"},{"code":"7503003406000","becomes":"RETIRED"}],
      "lots":{"count":1,"units":12,"byStore":[{"locationId":"oriente","name":"Oriente","units":12,"keptBefore":26,"keptAfter":38}]},
      "movements":{"saleItems":2,"receivings":1,"adjustments":0,"transfers":0,"countLines":0},
      "supplierCosts":[{"supplierName":"Mx","cost":11.45}],
      "squareLinks":1}}
    """

    static func preview(_ json: String = previewJSON) throws -> MergePreview {
        try JSONDecoder().decode(MergePreviewResponse.self, from: Data(json.utf8)).data
    }

    static func summary(_ preview: MergePreview) -> MergeSummary {
        MergeSummary(preview: preview, mergedName: "Gasa 10x10 c/10 Quirmex", keptName: "Gasa 10x10 c/10")
    }

    @Test("given the preview JSON, should decode every field, the cost as an exact Decimal")
    func decodesPreview() throws {
        let p = try Self.preview()
        #expect(p.barcodes.map(\.code) == ["7503003406099", "7503003406000"])
        #expect(p.lots.units == 12)
        #expect(p.lots.byStore.first?.keptAfter == 38)
        #expect(p.movements.saleItems == 2)
        #expect(p.supplierCosts.first?.cost == Decimal(string: "11.45"))
        #expect(p.squareLinks == 1)
    }

    @Test("given the merge response, should decode the merged id and moves without decoding `kept`")
    func decodesResult() throws {
        let json = """
        {"success":true,"data":{"kept":{"id":"keep","price":"20.00","weird":[1]},"mergedId":"gone",
         "moved":{"lots":2,"adjustments":0,"receivings":1,"saleItems":2,"transfers":0,"countLines":0,"barcodes":1},
         "squareLinks":0}}
        """
        let r = try JSONDecoder().decode(MergeResultResponse.self, from: Data(json.utf8)).data
        #expect(r.mergedId == "gone")
        #expect(r.moved.lots == 2)
        #expect(r.squareLinks == 0)
    }

    @Test("the request body should carry intoProductId")
    func request() throws {
        let body = try JSONEncoder().encode(MergeRequest(intoProductId: "keep"))
        #expect(String(decoding: body, as: UTF8.self) == #"{"intoProductId":"keep"}"#)
    }

    @Test("given the board's case, should draw the header and the lines in order")
    func lines() throws {
        let s = Self.summary(try Self.preview())
        #expect(s.leavingCaption == "Se archiva")
        #expect(s.leavingName == "Gasa 10x10 c/10 Quirmex")
        #expect(s.keptName == "Gasa 10x10 c/10")
        #expect(s.lines == [
            .init(label: "Código", value: "7503003406099 · adicional"),
            .init(label: "Código", value: "7503003406000 · ya no llega"),
            .init(label: "Existencia", value: "12 uds en 1 lote · Oriente"),
            .init(label: "Movimientos", value: "3 · ventas y recepción"),
            .init(label: "Costos de proveedor", value: "Mx $11.45"),
            .init(label: "Se mantiene", value: "nombre, precio y foto de este"),
        ])
    }

    @Test("given stock in a store and a Square link, the foot should say what each store gets and that it leaves Square")
    func footSquare() throws {
        let s = Self.summary(try Self.preview())
        #expect(s.foot == "Oriente pasa de 26 a 38 uds. El producto archivado sale de Square; sus ventas pasadas se quedan en el historial de este.")
        #expect(MergeSummary.noUndo == "No se puede deshacer.")
    }

    @Test("given no stock, no movements, no costs, no codes and no Square link, should say so")
    func empty() throws {
        let p = try Self.preview("""
        {"data":{"barcodes":[],"lots":{"count":0,"units":0,"byStore":[]},
         "movements":{"saleItems":0,"receivings":0,"adjustments":0,"transfers":0,"countLines":0},
         "supplierCosts":[],"squareLinks":0}}
        """)
        let s = Self.summary(p)
        #expect(s.lines == [
            .init(label: "Existencia", value: "0 uds"),
            .init(label: "Movimientos", value: "Ninguno"),
            .init(label: "Se mantiene", value: "nombre, precio y foto de este"),
        ])
        #expect(s.foot == "Las existencias no cambian. Sus ventas pasadas se quedan en el historial de este.")
    }

    @Test("given every movement kind, two stores and two lots, should list all kinds and stores")
    func many() throws {
        let p = try Self.preview("""
        {"data":{"barcodes":[],"lots":{"count":2,"units":6,"byStore":[
           {"locationId":"a","name":"Oriente","units":5,"keptBefore":0,"keptAfter":5},
           {"locationId":"b","name":"Farmacia Lolita","units":1,"keptBefore":7,"keptAfter":8}]},
         "movements":{"saleItems":1,"receivings":1,"adjustments":1,"transfers":1,"countLines":1},
         "supplierCosts":[{"supplierName":"Mx","cost":"11.45"},{"supplierName":"Nadro","cost":3}],"squareLinks":0}}
        """)
        let s = Self.summary(p)
        #expect(s.lines[0] == .init(label: "Existencia", value: "6 uds en 2 lotes · Oriente, Farmacia Lolita"))
        #expect(s.lines[1] == .init(label: "Movimientos", value: "5 · ventas, recepción, ajuste, traslado y conteo"))
        #expect(s.lines[2] == .init(label: "Costos de proveedor", value: "Mx $11.45, Nadro $3.00"))
        #expect(s.foot.hasPrefix("Oriente pasa de 0 a 5 uds. Farmacia Lolita pasa de 7 a 8 uds. Sus ventas"))
    }

    @Test("the toast should say how many units moved, with no units only the title",
          arguments: [(12, "Productos fusionados · 12 uds pasaron a este"),
                      (1, "Productos fusionados · 1 ud pasó a este"),
                      (0, "Productos fusionados")])
    func toast(units: Int, text: String) {
        #expect(MergeSummary.toast(units: units) == text)
    }

    // MARK: Refusals (by status; the API's Spanish shown as sent)

    @Test("given a 409 or 400 refusal, should show the API's text and not offer a retry",
          arguments: [NetworkError.httpError(statusCode: 409, message: "Las unidades no coinciden (Caja c/10 vs Caja c/20); no se pueden unir"),
                      NetworkError.httpError(statusCode: 400, message: "Los productos de Yastás no se unen"),
                      NetworkError.httpError(statusCode: 404, message: "Producto no encontrado")])
    func refused(error: NetworkError) {
        let f = MergeSummary.failure(for: error)
        #expect(f.message == error.errorDescription)
        #expect(f.canRetry == false)
    }

    @Test("given a refusal with no text, should fall back by status")
    func refusedNoText() {
        #expect(MergeSummary.failure(for: NetworkError.httpError(statusCode: 409, message: nil)).message == "No se pueden fusionar estos productos")
        #expect(MergeSummary.failure(for: NetworkError.unauthorized(message: nil)).message == "Solo el dueño puede fusionar productos")
        #expect(MergeSummary.failure(for: NetworkError.unauthorized(message: nil)).canRetry == false)
    }

    @Test("given Square's 502 or no connection, should show the text and offer a retry")
    func retryable() {
        let square = MergeSummary.failure(for: NetworkError.serverError(message: "No se pudo guardar en Square; no se cambió nada"))
        #expect(square.message == "No se pudo guardar en Square; no se cambió nada")
        #expect(square.canRetry)
        #expect(MergeSummary.failure(for: NetworkError.networkUnavailable).canRetry)
    }

    // MARK: A lost answer (the POST timed out): did the merge go through?

    @Test("given the preview answers again after a lost answer, the merge did not happen and retrying is safe")
    func lostAnswerNotMerged() {
        #expect(MergeSummary.afterLostAnswer(preview: nil) == .notMerged)
    }

    @Test("given the preview now refuses with 404 or 409, the merged product is gone: the merge went through",
          arguments: [404, 409])
    func lostAnswerMerged(status: Int) {
        #expect(MergeSummary.afterLostAnswer(preview: NetworkError.httpError(statusCode: status, message: "x")) == .merged)
    }

    @Test("given the preview can't be read either, the outcome is unknown")
    func lostAnswerUnknown() {
        #expect(MergeSummary.afterLostAnswer(preview: NetworkError.networkUnavailable) == .unknown)
        #expect(MergeSummary.afterLostAnswer(preview: NetworkError.serverError(message: "x")) == .unknown)
    }

    @Test("the unknown outcome says so and offers no blind retry")
    func unknownOutcomeText() {
        #expect(MergeSummary.unknownOutcome.message == "No sabemos si se fusionó. Revisa el producto antes de intentar de nuevo.")
        #expect(!MergeSummary.unknownOutcome.canRetry)
    }

    @Test("a lost answer is a timeout or no connection, never a refusal")
    func isLostAnswer() {
        #expect(MergeSummary.isLostAnswer(NetworkError.timeout))
        #expect(MergeSummary.isLostAnswer(NetworkError.networkUnavailable))
        #expect(!MergeSummary.isLostAnswer(NetworkError.httpError(statusCode: 409, message: "x")))
        #expect(!MergeSummary.isLostAnswer(NetworkError.serverError(message: "x")))
    }
}
