import Foundation
import Testing
@testable import FarmaciaKit

struct MedicationSuggestionTests {
    private let known = [ActiveIngredient(id: "a1", name: "Ácido acetilsalicílico", aliases: ["aspirina"]),
                         ActiveIngredient(id: "a2", name: "Paracetamol", aliases: [])]
    private let forms = MedicationLabels.forms
    private let routes = MedicationLabels.routes

    private func decode(_ json: String) throws -> MedicationSuggestion? {
        try JSONDecoder().decode(MedicationSuggestionResponse.self, from: Data(json.utf8)).data.suggestion
    }

    private func suggestion(confidence: String = "HIGH", form: String? = "TABLET", route: String? = "ORAL",
                            ingredients: String = #"[{"name":"ibuprofeno","concentrationValue":400,"concentrationUnit":"mg","order":0}]"#)
        throws -> MedicationSuggestion {
        try #require(try decode(#"""
        {"data":{"suggestion":{"source":"CURATED","ingredients":\#(ingredients),"form":\#(form.map { "\"\($0)\"" } ?? "null"),
        "route":\#(route.map { "\"\($0)\"" } ?? "null"),"formOptions":["TABLET"],"routeOptions":[],"concentrationOptions":["400mg"],
        "presentation":"Tableta 400mg — Caja c/10 tabletas","brand":"Advil","confidence":"\#(confidence)"}}}
        """#))
    }

    @Test("given the API's suggestion: null (parser can't tell), should decode as no suggestion")
    func decodesNull() throws {
        #expect(try decode(#"{"data":{"suggestion":null}}"#) == nil)
    }

    @Test("given a suggestion with a null concentration, should decode the ingredient without a dose")
    func decodesNullConcentration() throws {
        let s = try suggestion(ingredients: #"[{"name":"miel","concentrationValue":null,"concentrationUnit":null,"order":0}]"#)
        #expect(s.ingredients.first?.concentrationValue == nil)
        #expect(s.confidence == "HIGH")
        #expect(s.brand == "Advil")
    }

    @Test("given an empty card, should fill principio (title-cased), dose, unit, forma and vía and mark them detected")
    func fillsEmptyCard() throws {
        var card = MedicationInfoDraft()
        #expect(card.apply(try suggestion(), known: known, forms: forms, routes: routes))
        #expect(card.rows.map(\.name) == ["Ibuprofeno"])
        #expect(card.rows.map(\.dose) == ["400"])
        #expect(card.rows.map(\.unit) == ["mg"])
        #expect(card.form == "TABLET")
        #expect(card.route == "ORAL")
        #expect(card.detected == [.principios, .form, .route])
        #expect(card.detectionLabel == "Detectado del nombre")
    }

    @Test("given a lowercase name the known list has (by alias, without accents), should use the list's name")
    func mapsKnownName() throws {
        var card = MedicationInfoDraft()
        card.apply(try suggestion(ingredients: #"""
        [{"name":"aspirina","concentrationValue":500,"concentrationUnit":"mg","order":1},
         {"name":"paracetamol","concentrationValue":0.5,"concentrationUnit":"g","order":0}]
        """#), known: known, forms: forms, routes: routes)
        #expect(card.rows.map(\.name) == ["Paracetamol", "Ácido acetilsalicílico"])
        #expect(card.rows.map(\.dose) == ["0.5", "500"])
    }

    @Test("given a MEDIUM suggestion, should say verifícalo")
    func mediumSaysVerify() throws {
        var card = MedicationInfoDraft()
        card.apply(try suggestion(confidence: "MEDIUM"), known: known, forms: forms, routes: routes)
        #expect(card.detectionLabel == "Detectado del nombre · verifícalo")
    }

    @Test("given a forma or vía not on the card's lists, should leave it empty")
    func skipsUnknownEnum() throws {
        var card = MedicationInfoDraft()
        card.apply(try suggestion(form: "NEBULIZER", route: nil), known: known, forms: forms, routes: routes)
        #expect(card.form == "")
        #expect(card.route == "")
        #expect(card.detected == [.principios])
    }

    @Test("given fields the user already typed, should fill only the empty ones and not mark the typed ones")
    func neverOverwrites() throws {
        var card = MedicationInfoDraft()
        card.rows[0].dose = "200"
        card.route = "TOPICAL"
        card.apply(try suggestion(), known: known, forms: forms, routes: routes)
        #expect(card.rows.map(\.dose) == ["200"])
        #expect(card.rows.map(\.name) == [""])
        #expect(card.route == "TOPICAL")
        #expect(card.form == "TABLET")
        #expect(card.detected == [.form])
    }

    @Test("given a forma the user already typed, should keep it and mark only the empty fields")
    func keepsTypedForm() throws {
        var card = MedicationInfoDraft()
        card.form = "SYRUP"
        card.apply(try suggestion(), known: known, forms: forms, routes: routes)
        #expect(card.form == "SYRUP")
        #expect(!card.detected.contains(.form))
    }

    @Test("given a suggestion with nothing to fill, should report false and mark nothing")
    func nothingApplied() throws {
        var card = MedicationInfoDraft()
        #expect(!card.apply(try suggestion(form: nil, route: nil, ingredients: "[]"), known: known, forms: forms, routes: routes))
        #expect(card.detected.isEmpty)
        #expect(card.detectionLabel == nil)
    }

    @Test("given detected fields, should drop each one's mark when the user edits it")
    func editClearsMark() throws {
        var card = MedicationInfoDraft()
        card.apply(try suggestion(), known: known, forms: forms, routes: routes)
        card.form = "CAPSULE"
        #expect(card.detected == [.principios, .route])
        card.rows[0].dose = "600"
        #expect(card.detected == [.route])
        card.route = "ORAL"
        #expect(card.detected == [.route])
        card.route = "TOPICAL"
        #expect(card.detected.isEmpty)
        #expect(card.detectionLabel == nil)
    }

    @Test("given Nuevo producto, should parse only a medication category, a name of 4+ characters and an untouched card",
          arguments: [("Ibup", true, true, true), ("Ibu ", true, true, false), ("Ibuprofeno", false, true, false),
                      ("Ibuprofeno", true, false, false)])
    func shouldParse(name: String, medication: Bool, cardEmpty: Bool, expected: Bool) {
        #expect(MedicationSuggestion.shouldParse(name: name, isMedication: medication, cardEmpty: cardEmpty) == expected)
    }

    @Test("given Editar's card with only lab and marcas loaded, should still offer Detectar; once a principio, forma or vía is set, should not")
    func canDetect() {
        var card = MedicationInfoDraft(loading: nil, presentation: "Caja", labName: "Bayer", aliases: ["Advil"])
        #expect(card.canDetect)
        card.route = "ORAL"
        #expect(!card.canDetect)
        card.route = ""
        card.rows[0].name = "Ibu"
        #expect(!card.canDetect)
    }

    @Test("given the medication-suggestion refused ALREADY_A_MEDICATION, should say it is already linked, by code")
    func alreadyLinked() {
        let body = #"{"success":false,"code":"ALREADY_A_MEDICATION","definitionId":"d1","message":"x"}"#
        let error = NetworkError.from(statusCode: 400, body: Data(body.utf8)) ?? NetworkError.noData
        #expect(MedicationLink.message(for: error) == "Este producto ya está vinculado a un medicamento.")
    }
}
