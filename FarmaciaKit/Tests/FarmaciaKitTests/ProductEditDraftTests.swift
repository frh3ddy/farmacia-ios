import Foundation
import Testing
@testable import FarmaciaKit

/// Editar producto (S38 #21): PATCH /products/:id takes only what changed; `''` clears,
/// `null` is a 400, and `name` never goes with `useGeneratedName`.
struct ProductEditDraftTests {
    let draft = ProductEditDraft(name: "Gasa 10x10", description: "Estéril", categoryId: "cat-1",
                                 sku: "GASA-10", gtin: "7503003406051")

    func json(_ draft: ProductEditDraft) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(draft.body)) as? [String: Any])
    }

    @Test("given nothing changed, should send an empty body, not be dirty, and not save")
    func untouched() throws {
        #expect(try json(draft).isEmpty)
        #expect(!draft.isDirty)
        #expect(!draft.canSave)
    }

    @Test("given only the SKU changed, should send only sku (trimmed)")
    func onlyChanged() throws {
        var edit = draft
        edit.sku = "  GASA-11 "
        #expect(try json(edit) as NSDictionary == ["sku": "GASA-11"])
        #expect(edit.canSave)
    }

    @Test("given a field edited back to its value (or only spaces added), should not be dirty")
    func editedBack() {
        var edit = draft
        edit.name = " Gasa 10x10 "
        edit.sku = "X"
        edit.sku = "GASA-10"
        #expect(!edit.isDirty)
    }

    @Test("given description, SKU, code and category emptied, should send '' for each, never null")
    func clears() throws {
        var edit = draft
        edit.description = "  "
        edit.sku = ""
        edit.gtin = ""
        edit.categoryId = ""
        let body = try json(edit)
        #expect(body as NSDictionary == ["description": "", "sku": "", "gtin": "", "categoryId": ""])
        #expect(!body.values.contains { $0 is NSNull })
    }

    @Test("given a product with no description, typing one should send it; leaving it blank sends nothing")
    func fromNil() throws {
        let bare = ProductEditDraft(name: "Algodón", description: nil, categoryId: nil, sku: nil, gtin: nil)
        #expect(try json(bare).isEmpty)
        var edit = bare
        edit.description = "Rollo"
        edit.categoryId = "cat-2"
        #expect(try json(edit) as NSDictionary == ["description": "Rollo", "categoryId": "cat-2"])
    }

    @Test("given 'Usar nombre generado' on, should send useGeneratedName only, never with name")
    func generatedName() throws {
        var edit = draft
        edit.name = "Otro nombre"
        edit.useGeneratedName = true
        let body = try json(edit)
        #expect(body["useGeneratedName"] as? Bool == true)
        #expect(body["name"] == nil)
        #expect(edit.canSave)
    }

    @Test("given a blank name, should not save (the generated name doesn't need one)")
    func blankName() {
        var edit = draft
        edit.name = "  "
        #expect(edit.isDirty)
        #expect(!edit.canSave)
        edit.useGeneratedName = true
        #expect(edit.canSave)
    }

    @Test("given a code of 8, 12, 13 or 14 digits, should be valid",
          arguments: ["75030034", "750300340605", "7503003406099", "17503003406099"])
    func validCodes(code: String) {
        var edit = draft
        edit.gtin = code
        #expect(edit.gtinError == nil)
        #expect(edit.canSave)
    }

    @Test("given a code that isn't 8, 12, 13 or 14 digits, should say so and not save",
          arguments: ["1234567", "123456789", "75030034060A", "750300340605512"])
    func invalidCodes(code: String) {
        var edit = draft
        edit.gtin = code
        #expect(edit.gtinError == "El código de barras debe tener 8, 12, 13 o 14 dígitos")
        #expect(!edit.canSave)
    }

    @Test("given 0 + 13 digits, should send the 13 (the API stores the 13)")
    func leadingZero() throws {
        var edit = draft
        edit.gtin = "07503003406099"
        #expect(try json(edit) as NSDictionary == ["gtin": "7503003406099"])
    }

    @Test("given 0 + the current 13-digit code, should not be a change")
    func leadingZeroSame() {
        var edit = draft
        edit.gtin = "07503003406051"
        #expect(!edit.isDirty)
    }

    // MARK: With the codes (slice 3)

    var codes: BarcodeEditDraft {
        BarcodeEditDraft(ProductBarcodes(main: .init(code: "7503003406051", since: "2026-09-04T18:00:00Z", retiredAt: nil),
                                         extra: [.init(code: "7503003406068", since: "2026-09-04T18:00:00Z", retiredAt: nil)],
                                         retired: []))
    }

    @Test("given only the codes changed, Guardar should be on")
    func savesCodesOnly() {
        var changed = codes
        changed.makeMain("7503003406068")
        #expect(draft.canSave(codes: changed))
    }

    @Test("given nothing changed, or the codes not loaded, Guardar should be off")
    func nothingChanged() {
        #expect(!draft.canSave(codes: codes))
        #expect(!draft.canSave(codes: nil))
    }

    @Test("given changed codes but a blank name, Guardar should be off")
    func codesWithBlankName() {
        var changed = codes
        changed.makeMain("7503003406068")
        var edit = draft
        edit.name = "  "
        #expect(!edit.canSave(codes: changed))
    }

    @Test("given a stored code that isn't valid (no longer edited here), other changes should still save")
    func legacyCodeDoesNotBlock() {
        var edit = ProductEditDraft(name: "Gasa", description: nil, categoryId: nil, sku: nil, gtin: "12345")
        edit.name = "Gasa 10x10"
        #expect(edit.canSave)
        #expect(edit.canSave(codes: nil))
    }
}

/// The "FALTA 1 / FALTAN n" badge on Editar's Información card (board 9d3d4d6).
struct ProductInfoGapTests {
    func draft(brand: String = "", size: String = "", pieces: Int? = nil) -> ProductEditDraft {
        ProductEditDraft(name: "Gasa", description: nil, categoryId: nil, sku: nil, gtin: nil,
                         info: ProductInfo(brandName: brand, size: size, pieces: pieces), supportsInfo: true)
    }

    @Test("given marca, medida and piezas all empty, should be 3 missing and say FALTAN 3")
    func allEmpty() {
        #expect(draft().infoGapCount == 3)
        #expect(draft().infoGapLabel == "FALTAN 3")
    }

    @Test("given one empty, should say FALTA 1")
    func one() {
        let d = draft(brand: "Nipro", size: "10 × 10 cm")
        #expect(d.infoGapCount == 1)
        #expect(d.infoGapLabel == "FALTA 1")
    }

    @Test("given everything filled, should have no badge")
    func none() {
        let d = draft(brand: "Nipro", size: "10 × 10 cm", pieces: 10)
        #expect(d.infoGapCount == 0)
        #expect(d.infoGapLabel == nil)
    }

    @Test("given a blank marca, should count as missing")
    func blankBrand() {
        var d = draft(brand: "Nipro", size: "x", pieces: 10)
        d.info.brandName = "   "
        #expect(d.infoGapCount == 1)
    }

    @Test("given piezas that aren't a positive number, should count as missing")
    func badPieces() {
        var d = draft(brand: "Nipro", size: "x", pieces: 10)
        d.piecesText = "0"
        #expect(d.infoGapCount == 1)
        d.piecesText = "abc"
        #expect(d.infoGapCount == 1)
    }

    @Test("given piezas typed with spaces or a leading zero, should match that quick pick")
    func quickPickMatch() {
        var d = draft()
        d.piecesText = " 2"
        #expect(d.hasPieces(2))
        d.piecesText = "02"
        #expect(d.hasPieces(2))
        #expect(!d.hasPieces(3))
    }
}

/// After the PATCH goes through, a retry of Guardar (a later step failed) must not send it again.
struct ProductEditDraftSavedTests {
    func draft() -> ProductEditDraft {
        ProductEditDraft(name: "Gasa", description: "x", categoryId: nil, sku: "G1", gtin: nil,
                         info: ProductInfo(brandName: "Nipro", size: "5x5", pieces: 10), supportsInfo: true)
    }

    @Test("given the PATCH was sent, when marked saved, should have nothing left to send")
    func cleanAfterSaved() {
        var d = draft()
        d.description = "nuevo"
        d.info.size = "10x10"
        d.piecesText = "20"
        #expect(d.isDirty)
        d.markSaved()
        #expect(!d.isDirty)
    }

    @Test("given marked saved, when edited again, should send only the new change")
    func onlyNewChange() {
        var d = draft()
        d.description = "nuevo"
        d.markSaved()
        d.info.isSterile = true
        #expect(d.body.description == nil)
        #expect(d.body.isSterile == true)
    }
}

/// Switching Completo → Por partes starts the base name from the name already there.
struct ProductEditNameModeTests {
    func draft(name: String = "Gasa 10x10 c/10 Quirmex", base: String = "") -> ProductEditDraft {
        ProductEditDraft(name: name, description: nil, categoryId: nil, sku: nil, gtin: nil,
                         info: ProductInfo(baseName: base), supportsInfo: true)
    }

    @Test("given an empty base name, when switching to Por partes, should prefill it with the current name")
    func prefills() {
        var d = draft()
        d.selectNameMode(.parts)
        #expect(d.info.nameMode == .parts)
        #expect(d.info.baseName == "Gasa 10x10 c/10 Quirmex")
    }

    @Test("given a base name already typed, when switching to Por partes, should keep it")
    func keepsBase() {
        var d = draft(base: "Gasa")
        d.selectNameMode(.parts)
        #expect(d.info.baseName == "Gasa")
    }

    @Test("given the name was edited before switching, should prefill with the edited name, trimmed")
    func usesEditedName() {
        var d = draft()
        d.name = "  Gasa estéril  "
        d.selectNameMode(.parts)
        #expect(d.info.baseName == "Gasa estéril")
    }

    @Test("given switching back to Completo, should leave the base name alone")
    func backToWhole() {
        var d = draft()
        d.selectNameMode(.parts)
        d.selectNameMode(.whole)
        #expect(d.info.nameMode == .whole)
        #expect(d.info.baseName == "Gasa 10x10 c/10 Quirmex")
    }
}
