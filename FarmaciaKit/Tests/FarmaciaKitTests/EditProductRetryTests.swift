import Foundation
import Testing
@testable import FarmaciaKit

/// Editar review follow-ups: a retry after a partial save sends only what's left, Cancelar asks before throwing a
/// half-filled card away, a category change never overwrites an attribute, the name rules, and the attributes and
/// relink steps of Guardar.
struct EditProductRetryTests {
    typealias S = EditProductSaveTests

    @Test("given the fields and the relink saved and a later step failing, a retry should send only the presentación and marcas")
    func retryAfterRelink() {
        var edited = S.paracetamol
        edited.rows[0].dose = "650"
        edited.form = "SUSPENSION"
        edited.count = "10"
        edited.lab = "Pisa"
        edited.brands = "Tempra, Mejoral"
        let first = S.save(edited)
        #expect(first.steps == [.fields, .medication, .presentation, .aliases])
        var original = EditProductSave.baseline(S.paracetamol, edited: edited, saved: .fields)
        original = EditProductSave.baseline(original, edited: edited, saved: .medication)
        #expect(S.save(edited, original: original).steps == [.presentation, .aliases])
        original = EditProductSave.baseline(original, edited: edited, saved: .presentation)
        original = EditProductSave.baseline(original, edited: edited, saved: .aliases)
        #expect(S.save(edited, original: original).steps.isEmpty)
    }

    @Test("given the info card's marca saved by the PATCH, a retry should not send it again")
    func retryAfterInfoPatch() {
        var card = EditProductInfoCardTests.card()
        card["marca"] = "Le Roy"
        var draft = EditProductInfoCardTests.draft()
        let save = { (draft: ProductEditDraft) in
            EditProductSave(draft: draft, info: card, attributes: [], card: nil, originalCard: S.paracetamol,
                            linked: false, price: nil, currentPrice: nil, canEditPrice: false, codesDirty: false)
        }
        #expect(save(draft).patch?.labName == "Le Roy")
        draft.markSaved(card)
        #expect(save(draft).patch == nil)
    }

    @Test("given a half-filled card on a product without a definition, Cancelar should ask before discarding")
    func discardHalfFilledCard() {
        let card = S.med { $0.rows[0].name = "Paracetamol" }
        let save = S.save(card, original: S.med(), linked: false)
        #expect(!save.hasChanges)
        #expect(save.asksBeforeDiscarding)
        #expect(!S.save(S.paracetamol).asksBeforeDiscarding)
    }

    @Test("given only a presentación waiting for the definition, Cancelar should ask before discarding")
    func discardWaitingPresentation() {
        let card = S.med { $0.count = "20" }
        let save = S.save(card, original: S.med(), linked: false)
        #expect(save.presentationWaits)
        #expect(save.asksBeforeDiscarding)
    }

    @Test("given 20 rows and a category change moving a filled field out, should keep every attribute and block Guardar")
    func moveTemplateFull() {
        let rows = (1...20).map { ProductAttribute(key: "A\($0)", value: "v\($0)") }
        var card = EditProductInfoCardTests.card(attributes: rows, category: "Accesorios")
        card["color"] = "Azul"
        card.moveTemplate(category: "Material de curación", subcategory: nil)
        #expect(card.custom.rows.prefix(20).map(\.value) == rows.map(\.value))
        #expect(card.attributes.contains(.init(key: "Color", value: "Azul")))
        #expect(card.error == "Máximo 20 atributos por producto")
    }

    @Test("given a linked product whose name is built from parts renamed, should send nameMode WHOLE with the name")
    func renameLinkedParts() {
        var draft = ProductEditDraft(name: "Paracetamol 500 mg", description: nil, categoryId: nil, sku: nil, gtin: nil,
                                     info: ProductInfo(nameMode: .parts, baseName: "Paracetamol"), supportsInfo: false)
        draft.rename("Paracetamol 500 mg Genérico")
        #expect(draft.body.nameMode == "WHOLE")
        #expect(draft.body.name == "Paracetamol 500 mg Genérico")
        #expect(draft.canSave)
    }

    @Test("given a base name with c/10 and piezas 1, should still add c/1 (whole words, not a prefix)")
    func generatedNameWholeTokens() {
        #expect(GeneratedName.product(base: "Gasa c/10", info: ProductInfo(pieces: 1)) == "Gasa c/10 c/1")
        #expect(GeneratedName.product(base: "Gasa Quirmexa", info: ProductInfo(brandName: "Quirmex")) == "Gasa Quirmexa Quirmex")
        #expect(GeneratedName.product(base: "Gasa 10 cm × 10 cm", info: ProductInfo(size: "10 cm × 10 cm")) == "Gasa 10 cm × 10 cm")
    }

    @Test("given the info card's attributes changed, should PUT the whole list")
    func attributesPut() {
        var card = EditProductInfoCardTests.card(attributes: [.init(key: "Material", value: "Algodón")], category: "Accesorios")
        card["color"] = "Azul"
        let save = EditProductSave(draft: EditProductInfoCardTests.draft(), info: card,
                                   attributes: [.init(key: "Material", value: "Algodón")], card: nil,
                                   originalCard: S.paracetamol, linked: false, price: nil, currentPrice: nil,
                                   canEditPrice: false, codesDirty: false)
        #expect(save.attributes == ProductAttributesRequest(attributes: [.init(key: "Color", value: "Azul"),
                                                                         .init(key: "Material", value: "Algodón")]))
        #expect(save.steps == [.attributes])
        #expect(save.canSave)
    }

    @Test("given the product's attributes not loaded and the card holding some, should block Guardar")
    func attributesNotLoaded() {
        let card = EditProductInfoCardTests.card(attributes: [.init(key: "Material", value: "Algodón")], category: "Accesorios")
        let save = EditProductSave(draft: EditProductInfoCardTests.draft(), info: card, attributes: nil, card: nil,
                                   originalCard: S.paracetamol, linked: false, price: nil, currentPrice: nil,
                                   canEditPrice: false, codesDirty: false)
        #expect(save.attributes == nil)
        #expect(save.problem == "No se cargaron los atributos: cierra y vuelve a abrir Editar")
    }

    @Test("given a linked medicine's dose changed, should relink it with PUT")
    func linkedRelinkPut() throws {
        var card = S.paracetamol
        card.rows[0].dose = "650"
        let save = S.save(card)
        guard case .save(let definition, .put) = save.medication else {
            Issue.record("expected a PUT relink, got \(save.medication)")
            return
        }
        #expect(definition.ingredients.first?.concentrationValue == 650)
        #expect(save.steps == [.medication])
    }

    @Test("given DEFINITION_NOT_FOUND, should ask to check the card (no search sheet any more)")
    func definitionNotFound() {
        let error = NetworkError.from(statusCode: 404, body: Data(#"{"success":false,"code":"DEFINITION_NOT_FOUND","message":"x"}"#.utf8))
            ?? NetworkError.noData
        #expect(MedicationLink.message(for: error) == "Ese medicamento ya no existe. Revisa los datos e intenta de nuevo.")
    }
}
