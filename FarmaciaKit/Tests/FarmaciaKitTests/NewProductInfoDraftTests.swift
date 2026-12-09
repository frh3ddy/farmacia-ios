import Foundation
import Testing
@testable import FarmaciaKit

/// Nuevo producto's "Información del producto" card, any category but a medication's
/// (docs/design/boards/NewProduct.dc.html, ATTRS / SUGGEST / COLORS).
struct NewProductInfoDraftTests {
    private func draft(_ category: String, _ subcategory: String? = nil) -> NewProductInfoDraft {
        var draft = NewProductInfoDraft()
        draft.useTemplate(category: category, subcategory: subcategory)
        return draft
    }

    // MARK: Template

    @Test("given no category, should have no fields")
    func noCategory() {
        var info = NewProductInfoDraft()
        info.useTemplate(category: nil, subcategory: nil)
        #expect(info.fields.isEmpty)
    }

    @Test("given Accesorios, should show the board's marca, color, tamaño and piezas")
    func accesorios() {
        #expect(draft("Accesorios").fields.map(\.key) == ["marca", "color", "tamano", "piezas"])
        #expect(draft("Accesorios").summary == "Marca, color, tamaño y más")
    }

    @Test("given a subcategory with its own row in ATTRS, should use it over the category's")
    func subcategoryOverride() {
        #expect(draft("Accesorios", "Cepillos dentales").fields.map(\.key) == ["marca", "color", "dureza", "para", "piezas"])
        #expect(draft("Accesorios", "Otros").fields.map(\.key) == ["marca", "color", "tamano", "piezas"])
    }

    @Test("given the store's real category names, case and accents aside, should find the board's row",
          arguments: [
              ("Material de curación", nil, ["marca", "medida", "esteril", "piezas"]),
              ("Higiene y cuidado personal", "Fragancias", ["marca", "contenido", "variante"]),
              ("BEBES Y MATERNIDAD", "panales", ["marca", "talla", "piezas"]),
              ("Cuidado de la piel", nil, ["marca", "contenido", "tipo", "variante"]),
              ("Salud sexual", nil, ["marca", "piezas"]),
              ("Productos diversos", nil, ["marca", "color", "tamano", "contenido"]),
          ] as [(String, String?, [String])])
    func realNames(category: String, subcategory: String?, keys: [String]) {
        #expect(draft(category, subcategory).fields.map(\.key) == keys)
    }

    @Test("given a count typed, should keep at most 5 digits")
    func countSanitized() {
        var info = draft("Accesorios")
        info["piezas"] = "4 pzas 123456"
        #expect(info["piezas"] == "41234")
    }

    @Test("given a chip or color tapped twice, should pick it and then clear it")
    func toggle() {
        var info = draft("Accesorios")
        info.toggle("tamano", "Mediano")
        #expect(info["tamano"] == "Mediano")
        info.toggle("tamano", "Mediano")
        #expect(info["tamano"] == "")
    }

    // MARK: What it saves

    @Test("given a marca, should send it trimmed as the product's labName (Editar's Marca)")
    func brand() {
        var info = draft("Accesorios")
        #expect(info.labName == nil)
        info["marca"] = "  Colgate "
        #expect(info.labName == "Colgate")
    }

    @Test("given medida, estéril and piezas, should PATCH them as size, isSterile and pieces (Editar's fields)")
    func update() throws {
        var info = draft("Material de curación")
        #expect(info.update == nil)
        info["medida"] = " 10 × 10 cm "
        info.toggle("esteril", "No")
        info["piezas"] = "100"
        let body = try #require(info.update)
        #expect(body.size == "10 × 10 cm" && body.isSterile == false && body.pieces == 100)
        #expect(info.attributes.isEmpty)
    }

    @Test("given the other fields filled, should send them as attributes named by their label, then the custom rows")
    func attributes() {
        var info = draft("Productos diversos")
        info.toggle("color", "Azul")
        info.toggle("tamano", "Grande")
        info["contenido"] = "200"
        info.add(key: " Modelo ")
        info.custom.rows[0].value = " X1 "
        info.add()
        #expect(info.attributes == [
            ProductAttribute(key: "Color", value: "Azul"),
            ProductAttribute(key: "Tamaño", value: "Grande"),
            ProductAttribute(key: "Contenido", value: "200 ml"),
            ProductAttribute(key: "Modelo", value: "X1"),
        ])
        info[unit: "contenido"] = "g"
        #expect(info.attributes[2].value == "200 g")
    }

    @Test("given fields filled under another category, should send only the current category's")
    func categorySwitch() {
        var info = draft("Accesorios")
        info.toggle("color", "Rojo")
        info["piezas"] = "2"
        info.useTemplate(category: "Higiene y cuidado personal", subcategory: "Salud sexual")
        #expect(info.attributes.isEmpty)
        #expect(info.update?.pieces == 2)
    }

    @Test("given medida typed under Curación and then Accesorios picked, should not PATCH size")
    func staleMedida() {
        var info = draft("Material de curación")
        info["medida"] = "10 × 10 cm"
        info.useTemplate(category: "Accesorios", subcategory: nil)
        #expect(info.update == nil)
    }

    // MARK: Errors

    @Test("given the card can't be saved, should point at the field to fix (none when only the count is over)")
    func errorField() {
        var info = draft("Material de curación", "Jeringas")
        #expect(info.errorField == nil)
        info["aguja"] = String(repeating: "a", count: 201)
        #expect(info.errorField == .value("aguja"))
        info["aguja"] = ""
        info["piezas"] = "0"
        #expect(info.errorField == .value("piezas"))
        info["piezas"] = ""
        info.add()
        let id = info.custom.rows[0].id
        info.custom.rows[0].value = "Rojo"
        #expect(info.errorField == .attributeKey(id))
        info.custom.rows[0].key = "Modelo"
        info.custom.rows[0].value = String(repeating: "a", count: 201)
        #expect(info.errorField == .attributeValue(id))
        info.custom.rows[0].value = "X1"
        #expect(info.errorField == nil && info.error == nil)
    }

    @Test("given 0 piezas, should say so and not send them")
    func zeroPieces() {
        var info = draft("Accesorios")
        info["piezas"] = "0"
        #expect(info.error == "Las piezas deben ser un número entero mayor que cero")
        #expect(info.update == nil)
    }

    @Test("given a custom row named like a filled field, should flag it as repeated")
    func repeatedKey() throws {
        var info = draft("Accesorios")
        info.add(key: "color")
        info.custom.rows[0].value = "Verde"
        let row = try #require(info.custom.rows.first)
        #expect(info.error(for: row) == nil)
        info.toggle("color", "Azul")
        #expect(info.error(for: row) == "«color» ya está en la lista")
        #expect(info.error == "«color» ya está en la lista")
    }

    @Test("given a typed field over 200 letters, should refuse it")
    func longValue() {
        var info = draft("Material de curación", "Jeringas")
        info["aguja"] = String(repeating: "a", count: 201)
        #expect(info.error == "El valor de «Aguja» lleva hasta 200 letras")
    }

    @Test("given 20 attributes counting the filled fields, should stop adding rows")
    func limit() {
        var info = draft("Productos diversos")
        info.toggle("color", "Azul")
        for _ in 0..<19 { info.add() }
        #expect(!info.canAdd && info.custom.rows.count == 19)
        info.add()
        #expect(info.custom.rows.count == 19)
    }

    @Test("given typed fields and custom rows, should order the keyboard's stops top to bottom, chips and swatches skipped")
    func fieldOrder() {
        var info = draft("Material de curación", "Jeringas")
        info.add(key: "Modelo")
        let id = info.custom.rows[0].id
        #expect(info.fieldOrder == [.value("marca"), .value("aguja"), .value("piezas"), .attributeKey(id), .attributeValue(id)])
    }

    // MARK: Suggestions

    @Test("given the API's keys, should drop the card's own fields and the rows already added, at most 4")
    func suggestions() {
        var info = draft("Accesorios")
        info.add(key: "Material")
        #expect(info.suggestions(["Color", "Material", "Modelo", "Forma", "Aroma", "Talla"]) == ["Modelo", "Forma", "Aroma", "Talla"])
    }

    @Test("given no keys from the API, should fall back to the board's chips for the subcategory or the default")
    func suggestionsFallback() {
        #expect(draft("Accesorios", "Pilas").suggestions([]) == ["Tipo", "Voltaje"])
        #expect(draft("Accesorios").suggestions([]) == ["Aroma", "Modelo"])
    }
}
