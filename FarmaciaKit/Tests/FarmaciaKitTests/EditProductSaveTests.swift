import Foundation
import Testing
@testable import FarmaciaKit

/// Editar on Nuevo producto's cards: Información del producto loaded from the product, the name field, and what
/// Guardar sends (PATCH, price, relink, attributes, presentación, marcas) with its partial-failure line.
struct EditProductInfoCardTests {
    static let gauze = ProductInfo(brandName: "Quirmex", size: "10 cm × 10 cm", isSterile: true, pieces: 10)

    static func card(_ info: ProductInfo = gauze, attributes: [ProductAttribute] = [],
                     category: String? = "Material de curación", subcategory: String? = nil) -> NewProductInfoDraft {
        NewProductInfoDraft(loading: info, attributes: attributes, category: category, subcategory: subcategory)
    }

    static func draft(_ info: ProductInfo = gauze) -> ProductEditDraft {
        ProductEditDraft(name: "Gasa 10x10 c/10", description: nil, categoryId: "c1", sku: nil, gtin: nil,
                         info: info, supportsInfo: true)
    }

    @Test("given a curación product, should load marca, medida, estéril and piezas into the card")
    func loadsProductFields() {
        let card = Self.card()
        #expect(card["marca"] == "Quirmex")
        #expect(card["medida"] == "10 cm × 10 cm")
        #expect(card["esteril"] == "Sí")
        #expect(card["piezas"] == "10")
    }

    @Test("given the loaded card untouched, should change nothing on the product")
    func untouchedRoundTrip() {
        let draft = Self.draft().applying(Self.card())
        #expect(draft.body == .init())
    }

    @Test("given marca changed and piezas cleared on the card, should send labName and refuse the empty piezas")
    func overlay() throws {
        var card = Self.card()
        card["marca"] = "Le Roy"
        var draft = Self.draft().applying(card)
        #expect(draft.body.labName == "Le Roy")
        card["piezas"] = "12"
        #expect(Self.draft().applying(card).info.pieces == 12, "the name preview reads info.pieces")
        card["piezas"] = ""
        draft = Self.draft().applying(card)
        #expect(draft.piecesError != nil)
    }

    @Test("given a category whose card has no medida, should keep the product's medida as it is")
    func keepsFieldsOffTheCard() {
        let card = Self.card(category: "Accesorios")
        let draft = Self.draft().applying(card)
        #expect(draft.body.size == nil)
        #expect(draft.body.isSterile == nil)
    }

    @Test("given attributes named like the card's fields, should load them into the fields and the rest as rows")
    func loadsAttributes() {
        let card = Self.card(attributes: [.init(key: "Color", value: "Azul"), .init(key: "Tamaño", value: "Grande"),
                                          .init(key: "Material", value: "Algodón")],
                             category: "Accesorios")
        #expect(card["color"] == "Azul")
        #expect(card["tamano"] == "Grande")
        #expect(card.custom.rows.map(\.key) == ["Material"])
    }

    @Test("given an amount attribute like '200 ml', should load the number and the unit")
    func loadsAmount() {
        let card = Self.card(attributes: [.init(key: "Contenido", value: "200 g")], category: "Cuidado personal")
        #expect(card["contenido"] == "200")
        #expect(card[unit: "contenido"] == "g")
        #expect(card.custom.rows.isEmpty)
    }

    @Test("given a value the field can't show (not one of its chips), should keep it as a row")
    func oddValueStaysRow() {
        let card = Self.card(attributes: [.init(key: "Tamaño", value: "Jumbo")], category: "Accesorios")
        #expect(card["tamano"] == "")
        #expect(card.custom.rows.map(\.value) == ["Jumbo"])
    }

    @Test("given the loaded attributes in another order, should not count as a change")
    func attributesUnchanged() {
        let original: [ProductAttribute] = [.init(key: "Material", value: "Algodón"), .init(key: "Color", value: "Azul")]
        let card = Self.card(attributes: original, category: "Accesorios")
        #expect(!card.attributesChanged(from: original))
    }

    @Test("given a new category without a loaded field, should move its value to a row instead of dropping it")
    func carriesOverOnCategoryChange() {
        var card = Self.card(attributes: [.init(key: "Color", value: "Azul")], category: "Accesorios")
        card.moveTemplate(category: "Material de curación", subcategory: nil)
        #expect(card.attributes.contains(.init(key: "Color", value: "Azul")))
        #expect(card.custom.rows.map(\.key) == ["Color"])
        #expect(card["color"] == "")
    }
}

struct EditProductNameTests {
    static func parts() -> ProductEditDraft {
        ProductEditDraft(name: "Gasa Quirmex c/10", description: nil, categoryId: nil, sku: nil, gtin: nil,
                         info: ProductInfo(brandName: "Quirmex", pieces: 10, nameMode: .parts, baseName: "Gasa",
                                           nameParts: [.brand, .pieces]),
                         supportsInfo: true)
    }

    @Test("given a name built from parts renamed, should send nameMode WHOLE with the typed name")
    func renamePartsProduct() throws {
        var draft = Self.parts()
        draft.rename("Gasa estéril Quirmex")
        #expect(draft.body.nameMode == "WHOLE")
        #expect(draft.body.name == "Gasa estéril Quirmex")
    }

    @Test("given a parts product's name typed back as it was, should send nothing")
    func renameBack() {
        var draft = Self.parts()
        draft.rename("otro")
        draft.rename("Gasa Quirmex c/10 ")
        #expect(draft.body == .init())
    }

    @Test("given a base name that already has the marca and medida, should not repeat them")
    func generatedProductNameNoRepeat() {
        let info = ProductInfo(brandName: "Quirmex", size: "10x10", isSterile: true, pieces: 10)
        #expect(GeneratedName.product(base: "Gasa Quirmex 10x10", info: info) == "Gasa Quirmex 10x10 Estéril c/10")
        #expect(GeneratedName.product(base: "Gasa", info: info) == "Gasa Quirmex 10x10 Estéril c/10")
    }
}

struct EditProductSaveTests {
    static func med(_ edit: (inout MedicationInfoDraft) -> Void = { _ in }) -> MedicationInfoDraft {
        var draft = MedicationInfoDraft()
        edit(&draft)
        return draft
    }

    static let paracetamol = med {
        $0.rows[0].name = "Paracetamol"; $0.rows[0].dose = "500"; $0.form = "TABLET"; $0.route = "ORAL"
        $0.count = "20"; $0.lab = "Genomma"; $0.brands = "Tempra"
    }

    static let product = ProductEditDraft(name: "Paracetamol 500 mg", description: nil, categoryId: "m", sku: nil,
                                          gtin: nil, supportsInfo: false,
                                          medication: .init(presentation: "20 tabletas", requiresPrescription: false,
                                                            isControlled: false))

    static func save(_ card: MedicationInfoDraft, original: MedicationInfoDraft = paracetamol, linked: Bool = true,
                     draft: ProductEditDraft = product, price: Double? = 30, codesDirty: Bool = false) -> EditProductSave {
        EditProductSave(draft: draft, info: nil, attributes: [], card: card, originalCard: original, linked: linked,
                        price: price, currentPrice: 30, canEditPrice: true, codesDirty: codesDirty)
    }

    @Test("given nothing touched, should have nothing to save")
    func untouched() {
        let save = Self.save(Self.paracetamol)
        #expect(!save.hasChanges)
        #expect(save.steps.isEmpty)
    }

    @Test("given a linked medicine with a dose removed, should block Guardar with what's missing")
    func linkedIncomplete() {
        var card = Self.paracetamol
        card.rows[0].dose = ""
        let save = Self.save(card)
        #expect(save.problem == "Completa el principio activo con su dosis, la forma y la vía")
        #expect(!save.canSave)
    }

    @Test("given a product without a definition and a partial card, should ignore the definition and keep the presentación waiting")
    func unlinkedPartial() {
        let card = Self.med { $0.rows[0].name = "Paracetamol"; $0.count = "20"; $0.lab = "Genomma" }
        let save = Self.save(card, original: Self.med(), linked: false)
        #expect(save.medication == .unchanged)
        #expect(save.problem == nil)
        #expect(save.patch?.labName == "Genomma")
        #expect(save.presentation == nil)
        #expect(save.presentationWaits)
    }

    @Test("given a product without a definition and a full card, should POST the link and then the presentación")
    func unlinkedComplete() {
        let save = Self.save(Self.paracetamol, original: Self.med(), linked: false)
        guard case .save(_, .post) = save.medication else {
            Issue.record("expected a POST link, got \(save.medication)")
            return
        }
        #expect(save.presentation == "20 tabletas")
        #expect(save.aliases == ["Tempra"])
        #expect(save.steps == [.fields, .medication, .presentation, .aliases])
    }

    @Test("given only the presentación cleared on a linked medicine, should send '' after the rest")
    func presentationCleared() {
        var card = Self.paracetamol
        card.count = ""
        let save = Self.save(card)
        #expect(save.presentation == "")
        #expect(save.presentationPatch?.presentation == "")
        #expect(save.medication == .unchanged)
        #expect(save.steps == [.presentation])
    }

    @Test("given the lab emptied, should clear it with labId ''")
    func labCleared() {
        var card = Self.paracetamol
        card.lab = " "
        #expect(Self.save(card).patch?.labId == "")
    }

    @Test("given a new price, should send it; given 0, should refuse")
    func price() {
        #expect(Self.save(Self.paracetamol, price: 35).price == 35)
        #expect(Self.save(Self.paracetamol, price: 35).steps == [.price])
        #expect(Self.save(Self.paracetamol, price: 0).problem == "El precio debe ser mayor que cero")
    }

    @Test("given the money field's round trip off by a hair (19.990000000000002), should not count as a new price")
    func priceRoundTrip() {
        let save = EditProductSave(draft: Self.product, info: nil, attributes: [], card: nil, originalCard: Self.paracetamol,
                                   linked: true, price: 19.990000000000002, currentPrice: 19.99, canEditPrice: true,
                                   codesDirty: false)
        #expect(save.steps.isEmpty)
    }

    @Test("given codes changed only, should save just the codes")
    func codes() {
        #expect(Self.save(Self.paracetamol, codesDirty: true).steps == [.codes])
    }

    @Test("given a matched definition, should say its name and how many products use it")
    func existingLine() {
        let found = MedicationDefinitionSummary(id: "d", name: "Paracetamol 500mg Tableta", form: "TABLET", route: "ORAL",
                                                strength: "500mg", ingredients: [], productCount: 3)
        #expect(MedicationEditPlan.existingLine(found) == "Ya existe: Paracetamol 500mg Tableta · usado en 3 productos")
        let one = MedicationDefinitionSummary(id: "d", name: "X", form: "", route: "", strength: "", ingredients: [],
                                              productCount: 1)
        #expect(MedicationEditPlan.existingLine(one) == "Ya existe: X · usado en 1 producto")
        let old = MedicationDefinitionSummary(id: "d", name: "X", form: "", route: "", strength: "", ingredients: [])
        #expect(MedicationEditPlan.existingLine(old) == "Ya existe: X")
    }

    @Test("given a step failing after others saved, should say what saved and what didn't")
    func partialFailure() {
        let line = EditProductSave.failureMessage(saved: [.fields, .codes], pending: [.medication, .aliases],
                                                  reason: "Ese medicamento ya no existe.")
        #expect(line == "Se guardó: datos del producto, códigos de barras. No se guardó: medicamento, marcas conocidas. Ese medicamento ya no existe.")
        #expect(EditProductSave.failureMessage(saved: [], pending: [.fields], reason: "Sin conexión.") == "Sin conexión.")
    }
}

struct MedicationRelinkRefetchTests {
    private func refused(_ code: String) -> Error {
        NetworkError.from(statusCode: 400, body: Data(#"{"success":false,"code":"\#(code)","message":"x"}"#.utf8)) ?? NetworkError.noData
    }

    @Test("given the product changed under the relink, should re-fetch it (by code)",
          arguments: ["CHANGED_MEANWHILE", "NOT_A_MEDICATION", "ALREADY_A_MEDICATION"])
    func refetches(code: String) { #expect(MedicationLink.needsRefetch(refused(code))) }

    @Test("given any other refusal, should not re-fetch")
    func others() { #expect(!MedicationLink.needsRefetch(refused("DEFINITION_INVALID"))) }
}
