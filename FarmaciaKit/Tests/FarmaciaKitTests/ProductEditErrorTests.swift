import Foundation
import Testing
@testable import FarmaciaKit

/// What Editar producto shows when the API refuses a save or an archive: SKU_TAKEN
/// by its code (names the product that has it), the API's Spanish for the rest.
struct ProductEditErrorTests {
    func error(_ status: Int, _ json: String) throws -> NetworkError {
        try #require(NetworkError.from(statusCode: status, body: Data(json.utf8)))
    }

    @Test("given 409 SKU_TAKEN, should be a refusal that carries the product's name")
    func skuTakenRefusal() throws {
        let json = #"{"success":false,"code":"SKU_TAKEN","message":"Ya existe un producto con el SKU \"GASA\": Gasa 5x5","productId":"p2","productName":"Gasa 5x5"}"#
        guard case .refused(let refusal) = try error(409, json) else {
            Issue.record("expected .refused")
            return
        }
        #expect(refusal.code == "SKU_TAKEN")
        #expect(refusal.productId == "p2")
        #expect(refusal.productName == "Gasa 5x5")
    }

    @Test("given SKU_TAKEN, should say whose SKU it is, by the code whatever the message says")
    func skuTakenText() throws {
        let json = #"{"code":"SKU_TAKEN","message":"otro texto","productId":"p2","productName":"Gasa 5x5"}"#
        #expect(ProductEditDraft.message(for: try error(409, json)) == "Ese SKU ya es de «Gasa 5x5».")
    }

    @Test("given BARCODE_TAKEN (PUT /products/:id/barcodes), should say whose code it is, by the code whatever the message says")
    func barcodeTakenText() throws {
        let json = #"{"code":"BARCODE_TAKEN","message":"The code is taken","productId":"p2","productName":"Gasa 5x5"}"#
        #expect(ProductEditDraft.message(for: try error(409, json)) == "Ese código ya es de «Gasa 5x5».")
    }

    @Test("given BARCODE_TAKEN without a product name, should show the API's message")
    func barcodeTakenNoName() throws {
        let json = #"{"code":"BARCODE_TAKEN","message":"El código 7501 ya es de otro producto"}"#
        #expect(ProductEditDraft.message(for: try error(409, json)) == "El código 7501 ya es de otro producto")
    }

    @Test("given SKU_TAKEN without a product name, should show the API's message")
    func skuTakenNoName() throws {
        let json = #"{"code":"SKU_TAKEN","message":"Ya existe un producto con ese SKU"}"#
        #expect(ProductEditDraft.message(for: try error(409, json)) == "Ya existe un producto con ese SKU")
    }

    @Test("given a 400, 404, 409 or 502 without a code, should show the API's Spanish", arguments: [
        (400, "Manda el nombre o usa el nombre generado, no ambos"),
        (400, "Este producto no tiene un nombre generado"),
        (404, "Producto no encontrado"),
        (409, "Tiene existencias; ajústalas antes de archivar"),
        (502, "No se pudo guardar en Square; no se cambió nada"),
    ])
    func apiSpanish(status: Int, message: String) throws {
        let json = #"{"statusCode":\#(status),"message":"\#(message)"}"#
        #expect(ProductEditDraft.message(for: try error(status, json)) == message)
    }

    @Test("given 400 NOT_A_MEDICATION, should be a refusal with Editar's Spanish, by the code whatever the message says")
    func notAMedication() throws {
        let err = try error(400, #"{"success":false,"code":"NOT_A_MEDICATION","message":"otro texto"}"#)
        guard case .refused(let refusal) = err else {
            Issue.record("expected .refused")
            return
        }
        #expect(refusal.code == "NOT_A_MEDICATION")
        #expect(ProductEditDraft.message(for: err) == "Este producto no es un medicamento: no tiene receta, controlado ni presentación.")
    }

    @Test("given an error that isn't the API's, should show the fallback")
    func fallback() {
        #expect(ProductEditDraft.message(for: CancellationError()) == "No se pudo guardar el producto")
    }
}
