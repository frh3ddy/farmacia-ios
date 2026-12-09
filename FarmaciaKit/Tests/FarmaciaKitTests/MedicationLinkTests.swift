import Foundation
import Testing
@testable import FarmaciaKit

// Slice 7a "Vincular a un medicamento": POST /products/:id/medication { definitionId } | { definition }.

private let paracetamol = ActiveIngredient(id: "ai-1", name: "Paracetamol", aliases: ["Acetaminofén"])
private let ibuprofeno = ActiveIngredient(id: "ai-2", name: "Ibuprofeno", aliases: [])
private let acido = ActiveIngredient(id: "ai-3", name: "Ácido acetilsalicílico", aliases: ["Aspirina"])

private func json(_ value: some Encodable) throws -> [String: Any] {
    let data = try JSONEncoder().encode(value)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func filled() -> MedicationLinkDraft {
    var draft = MedicationLinkDraft()
    draft.mode = .new
    draft.form = "TABLET"
    draft.route = "ORAL"
    draft.strength = " 500 mg "
    draft.add(paracetamol)
    return draft
}

struct MedicationLinkDraftTests {
    @Test("given an existing definition picked, should send only its definitionId")
    func pickedBody() throws {
        var draft = MedicationLinkDraft()
        draft.picked = MedicationDefinitionSummary(id: "def-9", name: "Paracetamol 500mg Tableta", form: "TABLET",
                                                   route: "ORAL", strength: "500 mg", ingredients: [])
        let body = try json(try #require(draft.request))
        #expect(body as NSDictionary == ["definitionId": "def-9"] as NSDictionary)
    }

    @Test("given the pick mode and nothing picked, should have no request")
    func nothingPicked() {
        #expect(MedicationLinkDraft().request == nil)
    }

    @Test("given a complete new definition, should send form, route, the trimmed strength and the picked ingredient by id")
    func newBody() throws {
        var draft = filled()
        draft.name = "  "
        let body = try json(try #require(draft.request))
        let definition = try #require(body["definition"] as? [String: Any])
        #expect(body["definitionId"] == nil)
        #expect(definition["name"] == nil)
        #expect(definition["form"] as? String == "TABLET")
        #expect(definition["route"] as? String == "ORAL")
        #expect(definition["strength"] as? String == "500 mg")
        let ingredients = try #require(definition["ingredients"] as? [[String: Any]])
        #expect(ingredients.count == 1)
        #expect(ingredients[0] as NSDictionary == ["activeIngredientId": "ai-1"] as NSDictionary)
    }

    @Test("given a typed ingredient with an amount, should send its name, the amount as a number and the unit")
    func typedIngredient() throws {
        var draft = filled()
        draft.add(name: "  Cafeína ", matching: [paracetamol])
        let id = try #require(draft.ingredients.last?.id)
        draft.setAmount("65,5", unit: " mg ", for: id)
        draft.name = " Mi combinación "
        let request = try #require(draft.request)
        let definition = try #require(try json(request)["definition"] as? [String: Any])
        #expect(definition["name"] as? String == "Mi combinación")
        let typed = try #require((definition["ingredients"] as? [[String: Any]])?.last)
        #expect(typed["name"] as? String == "Cafeína")
        #expect(typed["activeIngredientId"] == nil)
        #expect((typed["concentrationValue"] as? NSNumber)?.doubleValue == 65.5)
        #expect(typed["concentrationUnit"] as? String == "mg")
    }

    @Test("given a typed name that is an existing ingredient or its alias (any case or accent), should add that ingredient by id",
          arguments: ["acetaminofen", "PARACETAMOL", "Ácido Acetilsalicílico"])
    func typedMatchesExisting(typed: String) {
        var draft = MedicationLinkDraft()
        draft.add(name: typed, matching: [paracetamol, acido])
        #expect(draft.ingredients.first?.activeIngredientId != nil)
    }

    @Test("given the same ingredient twice or a blank name, should add it once and nothing for the blank")
    func noDuplicates() {
        var draft = MedicationLinkDraft()
        draft.add(paracetamol)
        draft.add(name: "acetaminofén", matching: [paracetamol])
        draft.add(name: "   ", matching: [])
        draft.add(name: "Cafeína", matching: [])
        draft.add(name: "cafeina", matching: [])
        #expect(draft.ingredients.map(\.name) == ["Paracetamol", "Cafeína"])
    }

    @Test("given 10 ingredients, should allow no more (the API takes 1 to 10)")
    func ingredientCap() {
        var draft = MedicationLinkDraft()
        for n in 1...11 { draft.add(name: "Sustancia \(n)", matching: []) }
        #expect(draft.ingredients.count == 10)
        #expect(!draft.canAddIngredient)
    }

    @Test("given an amount left empty, should send no concentration (and no lone unit)")
    func emptyAmount() throws {
        var draft = filled()
        let id = try #require(draft.ingredients.first?.id)
        draft.setAmount("  ", unit: "mg", for: id)
        let request = try #require(draft.request)
        let definition = try #require(try json(request)["definition"] as? [String: Any])
        let ingredient = try #require((definition["ingredients"] as? [[String: Any]])?.first)
        #expect(ingredient["concentrationValue"] == nil)
        #expect(ingredient["concentrationUnit"] == nil)
    }

    @Test("given a new definition missing something, should name the first problem and build no request",
          arguments: [("form", "Elige la forma farmacéutica"), ("route", "Elige la vía de administración"),
                      ("strength", "Escribe la concentración, por ejemplo 500 mg"),
                      ("ingredients", "Agrega al menos un principio activo")])
    func missing(field: String, message: String) throws {
        var draft = filled()
        switch field {
        case "form": draft.form = ""
        case "route": draft.route = ""
        case "strength": draft.strength = "   "
        default: draft.remove(id: try #require(draft.ingredients.first?.id))
        }
        #expect(draft.problem == message)
        #expect(draft.request == nil)
    }

    @Test("given an amount that isn't a number above zero, should flag that ingredient and build no request",
          arguments: ["0", "-1", "abc", "1.2.3"])
    func badAmount(text: String) throws {
        var draft = filled()
        let row = try #require(draft.ingredients.first)
        draft.setAmount(text, unit: "mg", for: row.id)
        let message = "La cantidad de «Paracetamol» debe ser un número mayor que cero"
        #expect(draft.error(for: try #require(draft.ingredients.first)) == message)
        #expect(draft.problem == message)
        #expect(draft.request == nil)
    }

    @Test("given a complete new definition, should have no problem")
    func complete() {
        #expect(filled().problem == nil)
    }

    @Test("given a picked definition while in the new mode, should build the new one (the mode decides)")
    func modeDecides() throws {
        var draft = filled()
        draft.picked = MedicationDefinitionSummary(id: "def-9", name: "X", form: "TABLET", route: "ORAL",
                                                   strength: "1", ingredients: [])
        #expect(try json(try #require(draft.request))["definition"] != nil)
        draft.mode = .existing
        #expect(try json(try #require(draft.request))["definitionId"] as? String == "def-9")
    }
}

struct IngredientSuggestionTests {
    private let all = [acido, ibuprofeno, paracetamol] + (1...10).map {
        ActiveIngredient(id: "x\($0)", name: "Paramina \($0)", aliases: [])
    }

    @Test("given a query by alias without accents, should suggest the ingredient")
    func byAlias() {
        #expect(MedicationLinkDraft().suggestions(all, query: "aspir").map(\.id) == ["ai-3"])
        #expect(MedicationLinkDraft().suggestions(all, query: "ACETAMINOFEN").map(\.id) == ["ai-1"])
    }

    @Test("given a name query any case or accent, should match inside the name")
    func byName() {
        #expect(MedicationLinkDraft().suggestions(all, query: "acido").map(\.id) == ["ai-3"])
        #expect(MedicationLinkDraft().suggestions(all, query: "profe").map(\.id) == ["ai-2"])
    }

    @Test("given many matches, should cap at 6 and leave out ingredients already added")
    func capAndExclude() {
        var draft = MedicationLinkDraft()
        draft.add(paracetamol)
        let found = draft.suggestions(all, query: "para")
        #expect(found.count == 6)
        #expect(!found.contains(paracetamol))
    }

    @Test("given a blank query, should suggest nothing")
    func blank() {
        #expect(MedicationLinkDraft().suggestions(all, query: "  ").isEmpty)
    }
}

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
          arguments: [("DEFINITION_NOT_FOUND", 404, "Ese medicamento ya no existe. Búscalo de nuevo o crea uno."),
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
