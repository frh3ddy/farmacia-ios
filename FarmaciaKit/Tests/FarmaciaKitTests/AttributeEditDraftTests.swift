import Foundation
import Testing
@testable import FarmaciaKit

/// Editar's "Otros atributos" (#21 6c): free key/value rows, PUT /products/:id/attributes replaces the whole list.
struct AttributeEditDraftTests {
    let saved = [ProductAttribute(key: "Color", value: "Azul"), ProductAttribute(key: "Material", value: "Algodón")]

    @Test("given the saved attributes untouched, should not be dirty")
    func clean() {
        let draft = AttributeEditDraft(saved)
        #expect(!draft.isDirty)
        #expect(draft.error == nil)
        #expect(draft.rows.map(\.key) == ["Color", "Material"])
    }

    @Test("given an edited value, should send the whole list trimmed, in row order")
    func editedValue() {
        var draft = AttributeEditDraft(saved)
        draft.rows[0].value = "  Rosa "
        draft.rows[1].key = " Tela "
        #expect(draft.isDirty)
        #expect(draft.body == ProductAttributesRequest(attributes: [.init(key: "Color", value: "Rosa"), .init(key: "Tela", value: "Algodón")]))
    }

    @Test("given only spaces added around a value, should not be dirty")
    func whitespaceOnly() {
        var draft = AttributeEditDraft(saved)
        draft.rows[0].value = " Azul  "
        #expect(!draft.isDirty)
    }

    @Test("given a row removed, should send the rest")
    func removed() {
        var draft = AttributeEditDraft(saved)
        draft.remove(id: draft.rows[0].id)
        #expect(draft.body.attributes == [.init(key: "Material", value: "Algodón")])
        #expect(draft.isDirty)
    }

    @Test("given every row removed, should send an empty list")
    func removedAll() {
        var draft = AttributeEditDraft(saved)
        for row in draft.rows { draft.remove(id: row.id) }
        #expect(draft.body.attributes.isEmpty)
        #expect(draft.isDirty)
    }

    @Test("given Agregar atributo left blank, should leave the row out and stay clean")
    func blankRow() {
        var draft = AttributeEditDraft(saved)
        draft.add()
        #expect(draft.rows.count == 3)
        #expect(!draft.isDirty)
        #expect(draft.error == nil)
    }

    @Test("given rows added, should give each a new id")
    func ids() {
        var draft = AttributeEditDraft([])
        draft.add()
        draft.add(key: "Color")
        #expect(Set(draft.rows.map(\.id)).count == 2)
        #expect(draft.rows.last?.key == "Color")
    }

    @Test("given a name with no value, should name the attribute")
    func missingValue() {
        var draft = AttributeEditDraft([])
        draft.add(key: "Aroma")
        #expect(draft.error(for: draft.rows[0]) == "Escribe el valor de «Aroma»")
        #expect(draft.error == "Escribe el valor de «Aroma»")
    }

    @Test("given a value with no name, should ask for the name")
    func missingKey() {
        var draft = AttributeEditDraft([])
        draft.add()
        draft.rows[0].value = "Lavanda"
        #expect(draft.error == "Escribe el nombre del atributo")
    }

    @Test("given a name over 40 or a value over 200, should refuse it", arguments: [
        (String(repeating: "a", count: 41), "x", "El nombre del atributo lleva hasta 40 letras"),
        ("Aroma", String(repeating: "a", count: 201), "El valor de «Aroma» lleva hasta 200 letras"),
    ])
    func tooLong(key: String, value: String, message: String) {
        var draft = AttributeEditDraft([])
        draft.add(key: key)
        draft.rows[0].value = value
        #expect(draft.error == message)
    }

    @Test("given exactly 40 and 200 after trimming, should accept them")
    func atLimits() {
        var draft = AttributeEditDraft([])
        draft.add(key: " " + String(repeating: "a", count: 40) + " ")
        draft.rows[0].value = String(repeating: "b", count: 200) + "  "
        #expect(draft.error == nil)
    }

    @Test("given an emoji, should count it as the API does (UTF-16), so 20 emoji is 40")
    func utf16() {
        var draft = AttributeEditDraft([])
        draft.add(key: String(repeating: "😀", count: 21))
        draft.rows[0].value = "x"
        #expect(draft.error == "El nombre del atributo lleva hasta 40 letras")
    }

    @Test("given the same name twice in another case, should flag the second one only")
    func duplicate() {
        var draft = AttributeEditDraft(saved)
        draft.add(key: " color ")
        draft.rows[2].value = "Rojo"
        #expect(draft.error(for: draft.rows[0]) == nil)
        #expect(draft.error(for: draft.rows[2]) == "«color» ya está en la lista")
        #expect(draft.error == "«color» ya está en la lista")
    }

    @Test("given 20 rows, should not offer another; over 20 filled, should refuse")
    func limit() {
        var draft = AttributeEditDraft((1...20).map { ProductAttribute(key: "k\($0)", value: "v") })
        #expect(!draft.canAdd)
        draft.add()
        #expect(draft.rows.count == 20)
        var over = AttributeEditDraft((1...21).map { ProductAttribute(key: "k\($0)", value: "v") })
        over.rows[0].value = "w"
        #expect(over.error == "Máximo 20 atributos por producto")
    }

    @Test("given the API's keys, should suggest at most 4 not already on the product, in the API's order")
    func suggestions() {
        var draft = AttributeEditDraft(saved)
        draft.add(key: "aroma ")
        let keys = ["Color", "Aroma", "Tamaño", "MATERIAL", "Modelo", "Sabor", "Voltaje"]
        #expect(draft.suggestions(keys) == ["Tamaño", "Modelo", "Sabor", "Voltaje"])
    }

    @Test("given 20 rows, should suggest nothing")
    func noSuggestionsAtLimit() {
        let draft = AttributeEditDraft((1...20).map { ProductAttribute(key: "k\($0)", value: "v") })
        #expect(draft.suggestions(["Color"]).isEmpty)
    }

    @Test("given the PUT and attribute-keys responses, should decode them")
    func decode() throws {
        let put = try JSONDecoder().decode(ProductAttributesResponse.self, from: Data(#"{"success":true,"data":{"attributes":[{"key":"Color","value":"Azul"}]}}"#.utf8))
        #expect(put.data.attributes == [.init(key: "Color", value: "Azul")])
        let keys = try JSONDecoder().decode(AttributeKeysResponse.self, from: Data(#"{"success":true,"data":{"keys":[{"key":"Color","count":3},{"key":"Aroma","count":0}]}}"#.utf8))
        #expect(keys.data.keys.map(\.key) == ["Color", "Aroma"])
    }

    @Test("given the PUT body, should encode {attributes:[{key,value}]}")
    func encode() throws {
        let body = ProductAttributesRequest(attributes: [.init(key: "Color", value: "Azul")])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: [[String: String]]]
        #expect(json == ["attributes": [["key": "Color", "value": "Azul"]]])
    }
}

/// Guardar with the attributes: dirty attributes alone allow it; invalid ones block it.
struct AttributeSaveTests {
    let draft = ProductEditDraft(name: "Gasa", description: nil, categoryId: nil, sku: nil, gtin: nil, supportsInfo: true)

    @Test("given only the attributes changed, should allow Guardar")
    func attributesOnly() {
        var attributes = AttributeEditDraft([])
        attributes.add(key: "Color")
        attributes.rows[0].value = "Azul"
        #expect(draft.canSave(codes: nil, attributes: attributes))
    }

    @Test("given an attribute with no value, should block Guardar even with other changes")
    func invalidBlocks() {
        var edited = draft
        edited.sku = "GASA"
        var attributes = AttributeEditDraft([])
        attributes.add(key: "Color")
        #expect(edited.canSave(codes: nil, attributes: AttributeEditDraft([])))
        #expect(!edited.canSave(codes: nil, attributes: attributes))
    }

    @Test("given nothing changed anywhere, should not allow Guardar")
    func nothing() {
        #expect(!draft.canSave(codes: nil, attributes: AttributeEditDraft([])))
    }
}

/// PUT /products/:id/attributes refusals, by `code` (never the message), naming the key when the API sends it.
struct AttributeErrorTests {
    func error(_ json: String) throws -> NetworkError {
        try #require(NetworkError.from(statusCode: 400, body: Data(json.utf8)))
    }

    @Test("given ATTRIBUTE_KEY_DUPLICATE, should name the key whatever the message says")
    func duplicate() throws {
        let err = try error(#"{"success":false,"code":"ATTRIBUTE_KEY_DUPLICATE","message":"otro texto","key":"Color"}"#)
        guard case .refused(let refusal) = err else { Issue.record("expected .refused"); return }
        #expect(refusal.key == "Color")
        #expect(ProductEditDraft.message(for: err) == "El atributo «Color» está repetido.")
    }

    @Test("given ATTRIBUTE_INVALID with a key, should name it")
    func invalidKey() throws {
        let err = try error(#"{"code":"ATTRIBUTE_INVALID","message":"otro texto","key":"Aroma"}"#)
        #expect(ProductEditDraft.message(for: err)
                == "Revisa «Aroma»: el nombre lleva de 1 a 40 letras y el valor de 1 a 200.")
    }

    @Test("given ATTRIBUTE_INVALID with an empty or no key, should explain the limits", arguments: [
        #"{"code":"ATTRIBUTE_INVALID","message":"x","key":""}"#,
        #"{"code":"ATTRIBUTE_INVALID","message":"x"}"#,
    ])
    func invalidNoKey(json: String) throws {
        #expect(ProductEditDraft.message(for: try error(json))
                == "Cada atributo necesita un nombre (hasta 40 letras) y un valor (hasta 200).")
    }

    @Test("given ATTRIBUTE_LIMIT or PRODUCT_ARCHIVED, should read Editar's Spanish", arguments: [
        ("ATTRIBUTE_LIMIT", "Máximo 20 atributos por producto."),
        ("PRODUCT_ARCHIVED", "Este producto está archivado: ya no se edita."),
    ])
    func otherCodes(code: String, text: String) throws {
        #expect(ProductEditDraft.message(for: try error(#"{"code":"\#(code)","message":"otro texto"}"#)) == text)
    }
}
