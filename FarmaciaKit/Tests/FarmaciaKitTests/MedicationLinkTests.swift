import Foundation
import Testing
@testable import FarmaciaKit

// Slice 7a "Vincular a un medicamento": POST /products/:id/medication { definitionId } | { definition }.

struct MedicationLabelTests {
    @Test("given the API's form and route values, should read them in Spanish",
          arguments: [("TABLET", "Tableta"), ("OINTMENT", "Ungüento"), ("SUPPOSITORY", "Supositorio"), ("OTHER", "Otro")])
    func forms(raw: String, label: String) {
        #expect(MedicationLabels.form(raw) == label)
    }

    @Test("given a route value, should read it in Spanish",
          arguments: [("ORAL", "Oral"), ("OPHTHALMIC", "Oftálmica"), ("OTIC", "Ótica"), ("INHALED", "Inhalada")])
    func routes(raw: String, label: String) {
        #expect(MedicationLabels.route(raw) == label)
    }

    @Test("given a value the app doesn't know yet, should show it readable instead of blank")
    func unknown() {
        #expect(MedicationLabels.form("NEBULIZER_LIQUID") == "Nebulizer liquid")
        #expect(MedicationLabels.route("BUCCAL") == "Buccal")
    }

    @Test("given every documented form and route, should have a Spanish label for each")
    func allKnown() {
        #expect(MedicationLabels.forms.count == 15)
        #expect(MedicationLabels.routes.count == 11)
    }

    /// A server without them refuses them, so only its own list offers them.
    @Test("The three newer forms read in Spanish, with their unit, and aren't in the list for when options don't load",
          arguments: [("EFFERVESCENT_TABLET", "Tableta efervescente", "tabletas"), ("OVULE", "Óvulo", "piezas"), ("POWDER", "Polvo", "g")])
    func newerForms(raw: String, label: String, unit: String) {
        #expect(MedicationLabels.form(raw) == label)
        #expect(!MedicationLabels.forms.contains(raw))
        var draft = MedicationInfoDraft()
        draft.form = raw
        #expect(draft.presentationUnit == unit)
    }

    @Test("given a definition from the search, should describe it as form · route · strength in Spanish")
    func detail() {
        let def = MedicationDefinitionSummary(id: "d", name: "Paracetamol 500mg Tableta", form: "TABLET", route: "ORAL",
                                              strength: "500 mg", ingredients: [])
        #expect(def.detail == "Tableta · Oral · 500 mg")
    }

    @Test("given the definitions search JSON, should decode it, a null concentration included")
    func decode() throws {
        let data = Data("""
        {"success":true,"data":[{"id":"d1","name":"Paracetamol 500mg Tableta","form":"TABLET","route":"ORAL",
          "strength":"500 mg","ingredients":[{"name":"Paracetamol","concentrationValue":500,"concentrationUnit":"mg"},
          {"name":"Cafeína","concentrationValue":null,"concentrationUnit":null}]}]}
        """.utf8)
        let response = try JSONDecoder().decode(MedicationDefinitionsResponse.self, from: data)
        #expect(response.data.first?.ingredients.map(\.name) == ["Paracetamol", "Cafeína"])
        #expect(response.data.first?.ingredients.last?.concentrationValue == nil)
    }

    @Test("given the options and active-ingredients JSON, should decode them")
    func decodeLists() throws {
        let options = try JSONDecoder().decode(MedicationOptionsResponse.self, from: Data("""
        {"success":true,"data":{"forms":["TABLET"],"routes":["ORAL"]}}
        """.utf8))
        #expect(options.data.forms == ["TABLET"])
        let list = try JSONDecoder().decode(ActiveIngredientsResponse.self, from: Data("""
        {"success":true,"activeIngredients":[{"id":"a","name":"Paracetamol","aliases":["Acetaminofén"]}]}
        """.utf8))
        #expect(list.activeIngredients == [ActiveIngredient(id: "a", name: "Paracetamol", aliases: ["Acetaminofén"])])
    }
}

struct MedicationLinkErrorTests {
    private func refused(_ code: String, status: Int = 400, extra: String = "") -> Error {
        let body = Data(#"{"success":false,"code":"\#(code)","message":"server words"\#(extra)}"#.utf8)
        return NetworkError.from(statusCode: status, body: body) ?? NetworkError.noData
    }

    @Test("given DEFINITION_INVALID, should name the field by the code, never the message",
          arguments: [("form", "Elige la forma farmacéutica."), ("route", "Elige la vía de administración."),
                      ("strength", "Escribe la concentración, por ejemplo 500 mg."),
                      ("ingredients", "Revisa los principios activos: de 1 a 10, cada uno con nombre y, si lleva cantidad, mayor que cero."),
                      ("definition", "Faltan datos del medicamento. Vuelve a elegirlo o a llenarlo.")])
    func invalid(field: String, message: String) {
        #expect(MedicationLink.message(for: refused("DEFINITION_INVALID", extra: #","field":"\#(field)""#)) == message)
    }

    @Test("given the other refusals, should read them by code",
          arguments: [("DEFINITION_NOT_FOUND", 404, "Ese medicamento ya no existe. Revisa los datos e intenta de nuevo."),
                      ("ALREADY_A_MEDICATION", 400, "Este producto ya está vinculado a un medicamento."),
                      ("NOT_A_MEDICATION", 400, "Este producto ya no está vinculado a un medicamento."),
                      ("PRODUCT_ARCHIVED", 400, "Este producto está archivado: ya no se edita.")])
    func refusals(code: String, status: Int, message: String) {
        #expect(MedicationLink.message(for: refused(code, status: status)) == message)
    }

    @Test("given a link answered ALREADY_A_MEDICATION (a retry after a lost answer), should count it as linked")
    func linkRetry() {
        #expect(MedicationLink.failure(linking: refused("ALREADY_A_MEDICATION", extra: #","definitionId":"d""#)) == nil)
        #expect(MedicationLink.failure(linking: refused("DEFINITION_NOT_FOUND", status: 404)) != nil)
    }

    @Test("given an unlink answered NOT_A_MEDICATION, should count it as unlinked")
    func unlinkRetry() {
        #expect(MedicationLink.failure(unlinking: refused("NOT_A_MEDICATION")) == nil)
        #expect(MedicationLink.failure(unlinking: refused("PRODUCT_ARCHIVED")) == "Este producto está archivado: ya no se edita.")
    }
}

// Editar of a linked medication: GET /products/:id sends `medicationDefinition` (read-only card).
@Suite struct MedicationDefinitionCardTests {
    @Test func decodesTheProductPayloadIgnoringOrder() throws {
        let data = Data("""
        {"id":"d1","name":"Paracetamol","form":"TABLET","route":"ORAL","strength":"500 mg",
         "ingredients":[{"name":"Paracetamol","concentrationValue":500,"concentrationUnit":"mg","order":1},
                        {"name":"Cafeína","concentrationValue":null,"concentrationUnit":null,"order":2}]}
        """.utf8)
        let def = try JSONDecoder().decode(MedicationDefinitionSummary.self, from: data)
        #expect(def.detail == "Tableta · Oral · 500 mg")
        #expect(def.ingredientLines == ["Paracetamol 500 mg", "Cafeína"])
    }

    @Test func decimalConcentrationKeepsItsFraction() {
        let def = MedicationDefinitionSummary(id: "d", name: "x", form: "TABLET", route: "ORAL", strength: "",
            ingredients: [.init(name: "Levotiroxina", concentrationValue: 0.5, concentrationUnit: "mg")])
        #expect(def.ingredientLines == ["Levotiroxina 0.5 mg"])
    }
}
