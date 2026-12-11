import Foundation
import Testing
@testable import FarmaciaKit

/// Editar producto's medication card: relink (PUT /products/:id/medication) and its refusals.
struct MedicationRelinkErrorTests {
    private func refused(_ code: String, status: Int = 400) -> Error {
        let body = Data(#"{"success":false,"code":"\#(code)","message":"server words"}"#.utf8)
        return NetworkError.from(statusCode: status, body: body) ?? NetworkError.noData
    }

    @Test("given a relink answered CHANGED_MEANWHILE, should ask to retry, by code not message")
    func changedMeanwhile() {
        #expect(MedicationLink.message(for: refused("CHANGED_MEANWHILE"))
            == "Alguien cambió este producto mientras lo editabas. Intenta de nuevo.")
    }
}

/// POST /products/medication-definitions/match and GET /products/:id's medicationDefinition.productCount.
struct MedicationMatchDecodingTests {
    @Test("given a match with productCount, should decode the definition and its count")
    func match() throws {
        let json = #"{"data":{"definition":{"id":"d1","name":"Paracetamol 500mg Tableta","form":"TABLET","route":"ORAL","strength":"500mg","productCount":3,"ingredients":[{"name":"Paracetamol","concentrationValue":500,"concentrationUnit":"mg"}]}}}"#
        let found = try JSONDecoder().decode(MedicationMatchResponse.self, from: Data(json.utf8)).data.definition
        #expect(found?.id == "d1" && found?.productCount == 3)
    }

    @Test("given no match, should decode a null definition")
    func noMatch() throws {
        let json = #"{"data":{"definition":null}}"#
        #expect(try JSONDecoder().decode(MedicationMatchResponse.self, from: Data(json.utf8)).data.definition == nil)
    }

    @Test("given a definition from a server without productCount, should still decode with nil")
    func oldServer() throws {
        let json = #"{"id":"d1","name":"X","form":"TABLET","route":"ORAL","strength":"","ingredients":[]}"#
        #expect(try JSONDecoder().decode(MedicationDefinitionSummary.self, from: Data(json.utf8)).productCount == nil)
    }
}

/// Editar loads Nuevo producto's card from the product: its definition, manual presentación, laboratorio and aliases.
struct MedicationInfoDraftLoadingTests {
    private func definition(_ ingredients: [(String, Double?, String?)], form: String = "TABLET",
                            route: String = "ORAL") -> MedicationDefinitionSummary {
        .init(id: "d1", name: "n", form: form, route: route, strength: "s",
              ingredients: ingredients.map { .init(name: $0.0, concentrationValue: $0.1, concentrationUnit: $0.2) })
    }

    /// What the server would hand back after the create stored `draft`.
    private func reloaded(_ draft: MedicationInfoDraft) throws -> MedicationInfoDraft {
        let body = draft.body()
        let med = try #require(body.medication)
        let summary = MedicationDefinitionSummary(
            id: "d1", name: med.name, form: med.form, route: med.route, strength: med.strength,
            ingredients: med.activeIngredients.map {
                .init(name: $0.name, concentrationValue: $0.concentrationValue.map { NSDecimalNumber(decimal: $0).doubleValue },
                      concentrationUnit: $0.concentrationUnit)
            })
        return MedicationInfoDraft(loading: summary, presentation: body.manualPresentation, labName: body.labName,
                                   aliases: body.searchAliases)
    }

    private static func make(_ edit: (inout MedicationInfoDraft) -> Void) -> MedicationInfoDraft {
        var draft = MedicationInfoDraft()
        edit(&draft)
        return draft
    }

    static let typical: [MedicationInfoDraft] = [
        make { $0.rows[0].name = "Paracetamol"; $0.rows[0].dose = "500"; $0.form = "TABLET"; $0.route = "ORAL"
               $0.box = "Caja"; $0.count = "20"; $0.lab = "Genomma"; $0.brands = "Tempra, Tylenol" },
        make { $0.rows[0].name = "Amoxicilina"; $0.rows[0].dose = "500"; $0.addRow(); $0.rows[1].name = "Ácido clavulánico"
               $0.rows[1].dose = "125"; $0.form = "TABLET"; $0.route = "ORAL"; $0.count = "14" },
        make { $0.rows[0].name = "Ibuprofeno"; $0.rows[0].dose = "100"; $0.rows[0].unit = "mg/5 ml"; $0.form = "SUSPENSION"
               $0.route = "ORAL"; $0.box = "Frasco"; $0.count = "120" },
        make { $0.rows[0].name = "Salbutamol"; $0.rows[0].dose = "0.5"; $0.rows[0].unit = "%"; $0.form = "SOLUTION"
               $0.route = "INHALED"; $0.box = "Caja"; $0.count = "10"; $0.presentationUnit = "ampolletas" },
        make { $0.rows[0].name = "Diclofenaco"; $0.rows[0].dose = "1"; $0.rows[0].unit = "%"; $0.form = "GEL"
               $0.route = "TOPICAL"; $0.box = "Tubo" },
    ]

    @Test("given a typical medicine saved and loaded back, should give the same card", arguments: typical)
    func roundTrip(draft: MedicationInfoDraft) throws {
        let loaded = try reloaded(draft)
        #expect(loaded.body() == draft.body())
        #expect(loaded.rows.map { [$0.name, $0.dose, $0.unit] } == draft.rows.map { [$0.name, $0.dose, $0.unit] })
        #expect([loaded.form, loaded.route, loaded.box, loaded.count, loaded.presentationUnit, loaded.lab]
            == [draft.form, draft.route, draft.box, draft.count, draft.presentationUnit, draft.lab])
    }

    @Test("given a presentación the chips can't build, should keep it as typed text, not lose it")
    func unknownPresentation() {
        let text = "Tableta 500mg — Caja c/20 tabletas"
        let loaded = MedicationInfoDraft(loading: definition([("Paracetamol", 500, "mg")]), presentation: text,
                                         labName: nil, aliases: nil)
        #expect(loaded.box.isEmpty && loaded.count.isEmpty)
        #expect(loaded.presentation == text && loaded.body().manualPresentation == text)
    }

    @Test("given a typed presentación and then a box picked, should save the chips'")
    func chipsWin() {
        var loaded = MedicationInfoDraft(loading: nil, presentation: "2 blísters de 10", labName: nil, aliases: nil)
        loaded.toggleBox("Caja")
        #expect(loaded.presentation == "Caja")
    }

    @Test("given a dose of 0.25 and 1000 from the server's numbers, should show 0.25 and 1000, never 1,000 or 0.250")
    func doses() {
        let loaded = MedicationInfoDraft(loading: definition([("A", 0.25, "mg"), ("B", 1000, "mcg"), ("C", nil, nil)]),
                                         presentation: nil, labName: nil, aliases: nil)
        #expect(loaded.rows.map { [$0.name, $0.dose, $0.unit] } == [["A", "0.25", "mg"], ["B", "1000", "mcg"], ["C", "", "mg"]])
    }

    @Test("given no definition, should be the empty card with the product's laboratorio and aliases")
    func noDefinition() {
        let loaded = MedicationInfoDraft(loading: nil, presentation: nil, labName: "Bayer", aliases: ["Aspirina"])
        #expect(loaded.rows.count == 1 && loaded.rows[0].name.isEmpty && loaded.form.isEmpty && loaded.presentation == nil)
        #expect(loaded.lab == "Bayer" && loaded.brands == "Aspirina")
    }
}

/// Guardar in Editar: what the medication card sends, if anything (only this product is relinked).
struct MedicationEditPlanTests {
    private static let ibuprofeno = MedicationDefinitionSummary(
        id: "d-ibu", name: "Ibuprofeno 400mg Tableta", form: "TABLET", route: "ORAL", strength: "400mg",
        ingredients: [.init(name: "Ibuprofeno", concentrationValue: 400, concentrationUnit: "mg")])

    private func loaded(_ definition: MedicationDefinitionSummary? = ibuprofeno) -> MedicationInfoDraft {
        MedicationInfoDraft(loading: definition, presentation: "Caja c/20 tabletas", labName: "Genomma", aliases: ["Advil"])
    }

    @Test("given the card as loaded, should send nothing")
    func untouched() {
        #expect(MedicationEditPlan(original: loaded(), edited: loaded(), linked: true) == .unchanged)
    }

    @Test("given only laboratorio, marcas or presentación changed, should not relink")
    func productFieldsOnly() {
        var edited = loaded()
        edited.lab = "Bayer"
        edited.brands = "Motrin"
        edited.toggleBox("Frasco")
        #expect(MedicationEditPlan(original: loaded(), edited: edited, linked: true) == .unchanged)
    }

    @Test("given a principio retyped in another case, accents or spaces, or the dose as 400.0, should not relink")
    func cosmetic() {
        var edited = loaded()
        edited.rows[0].name = "  IBUPRÓFENO "
        edited.rows[0].dose = "400.0"
        #expect(MedicationEditPlan(original: loaded(), edited: edited, linked: true) == .unchanged)
    }

    @Test("given two principios swapped, should not relink")
    func reordered() {
        let combo = MedicationDefinitionSummary(
            id: "d2", name: "n", form: "TABLET", route: "ORAL", strength: "500mg/125mg",
            ingredients: [.init(name: "Amoxicilina", concentrationValue: 500, concentrationUnit: "mg"),
                          .init(name: "Ácido clavulánico", concentrationValue: 125, concentrationUnit: "mg")])
        var edited = loaded(combo)
        edited.rows.reverse()
        #expect(MedicationEditPlan(original: loaded(combo), edited: edited, linked: true) == .unchanged)
    }

    @Test("given a linked product's dose changed, should relink by PUT with the create's definition, name left to the server")
    func doseChanged() {
        var edited = loaded()
        edited.rows[0].dose = "600"
        let expected = MedicationLinkRequest.Definition(
            name: nil, form: "TABLET", route: "ORAL", strength: "600mg",
            ingredients: [.init(name: "Ibuprofeno", activeIngredientId: nil, concentrationValue: 600, concentrationUnit: "mg")])
        #expect(MedicationEditPlan(original: loaded(), edited: edited, linked: true) == .save(expected, .put))
    }

    @Test("given a typed name that is a listed ingredient's alias, should send the list's name")
    func knownName() {
        var edited = loaded()
        edited.rows[0].name = "acetaminofen"
        edited.rows[0].dose = "500"
        let known = [ActiveIngredient(id: "i1", name: "Paracetamol", aliases: ["Acetaminofén"])]
        guard case .save(let definition, _) = MedicationEditPlan(original: loaded(), edited: edited, linked: true, known: known)
        else { Issue.record("expected a save"); return }
        #expect(definition.ingredients.map(\.name) == ["Paracetamol"])
    }

    @Test("given a product with no definition and a filled card, should link by POST")
    func firstLink() {
        var edited = loaded(nil)
        edited.rows[0].name = "Ibuprofeno"
        edited.rows[0].dose = "400"
        edited.form = "TABLET"
        edited.route = "ORAL"
        guard case .save(_, let method) = MedicationEditPlan(original: loaded(nil), edited: edited, linked: false)
        else { Issue.record("expected a save"); return }
        #expect(method == .post)
    }

    @Test("given a product with no definition and the card left empty, should send nothing")
    func emptyStaysEmpty() {
        #expect(MedicationEditPlan(original: loaded(nil), edited: loaded(nil), linked: false) == .unchanged)
    }

    @Test("given a changed card missing a dose, forma or vía, should wait (removing the info is not offered)")
    func incomplete() {
        var noDose = loaded()
        noDose.rows[0].dose = ""
        var noRoute = loaded()
        noRoute.route = ""
        #expect(MedicationEditPlan(original: loaded(), edited: noDose, linked: true) == .incomplete)
        #expect(MedicationEditPlan(original: loaded(), edited: noRoute, linked: true) == .incomplete)
    }

    @Test("given the match endpoint found a definition, should reuse it by id; none, should send the definition")
    func reuse() {
        let definition = MedicationLinkRequest.Definition(name: nil, form: "TABLET", route: "ORAL", strength: "600mg",
                                                          ingredients: [])
        let found = MedicationDefinitionSummary(id: "d-600", name: "n", form: "TABLET", route: "ORAL", strength: "600 mg",
                                                ingredients: [], productCount: 4)
        #expect(MedicationEditPlan.request(definition, match: found, currentId: "d-ibu") == MedicationLinkRequest(definitionId: "d-600"))
        #expect(MedicationEditPlan.request(definition, match: nil, currentId: "d-ibu") == MedicationLinkRequest(definition: definition))
    }

    @Test("given the match is the definition the product already has but the card changed, should send the definition so the server answers (NO_CHANGE for a lost dose)")
    func sameAsCurrent() {
        let definition = MedicationLinkRequest.Definition(name: nil, form: "TABLET", route: "ORAL", strength: "400mg",
                                                          ingredients: [])
        #expect(MedicationEditPlan.request(definition, match: Self.ibuprofeno, currentId: "d-ibu") == MedicationLinkRequest(definition: definition))
    }
}

/// Editar's name icon: what the name will read (a preview; the server's name wins after saving).
struct GeneratedNameTests {
    private static let ibuprofeno = MedicationDefinitionSummary(
        id: "d-ibu", name: "n", form: "TABLET", route: "ORAL", strength: "400mg",
        ingredients: [.init(name: "Ibuprofeno", concentrationValue: 400, concentrationUnit: "mg")])

    private func card(_ ingredients: [(String, String, String)], form: String) -> MedicationInfoDraft {
        var draft = MedicationInfoDraft()
        draft.rows = ingredients.map { var row = MedicationInfoDraft.Row(); row.name = $0.0; row.dose = $0.1; row.unit = $0.2; return row }
        draft.form = form
        draft.route = "ORAL"
        return draft
    }

    @Test("given the card's principios, forma and vía untouched, should show the server's generated name")
    func serverName() {
        let loaded = MedicationInfoDraft(loading: Self.ibuprofeno, presentation: nil, labName: nil, aliases: nil)
        var edited = loaded
        edited.lab = "Bayer"
        #expect(GeneratedName.medication(original: loaded, edited: edited, server: "Ibuprofeno 400mg Tableta (server)")
            == "Ibuprofeno 400mg Tableta (server)")
        #expect(GeneratedName.medication(original: loaded, edited: edited, server: nil) == "Ibuprofeno 400mg Tableta")
    }

    @Test("given an edited card, should mirror ops deriveName: names by /, doses by / with no space, then the forma",
          arguments: [
            ([("Ibuprofeno", "600", "mg")], "TABLET", "Ibuprofeno 600mg Tableta"),
            ([("Amoxicilina", "500", "mg"), ("Ácido clavulánico", "125", "mg")], "TABLET",
             "Amoxicilina/Ácido clavulánico 500mg/125mg Tableta"),
            ([("Salbutamol", "0.5", "%")], "SOLUTION", "Salbutamol 0.5% Solución"),
            ([("Ibuprofeno", "100", "mg/5 ml")], "SUSPENSION", "Ibuprofeno 100mg/5 ml Suspensión"),
            ([("Diclofenaco", "1.50", "%")], "OINTMENT", "Diclofenaco 1.5% Ungüento"),
          ])
    func preview(ingredients: [(String, String, String)], form: String, expected: String) {
        let loaded = MedicationInfoDraft(loading: Self.ibuprofeno, presentation: nil, labName: nil, aliases: nil)
        #expect(GeneratedName.medication(original: loaded, edited: card(ingredients, form: form), server: "old") == expected)
    }

    @Test("given an edited card that can't make a definition, should have no name to offer")
    func incomplete() {
        let loaded = MedicationInfoDraft(loading: Self.ibuprofeno, presentation: nil, labName: nil, aliases: nil)
        #expect(GeneratedName.medication(original: loaded, edited: card([("Ibuprofeno", "", "mg")], form: "TABLET"), server: "old") == nil)
    }

    @Test("given a non-medicine's info, should build Por partes' name with every part that has a value")
    func product() {
        let info = ProductInfo(brandName: " Le Roy ", size: "10 x 10 cm", isSterile: true, pieces: 100)
        #expect(GeneratedName.product(base: "Gasa", info: info) == "Gasa Le Roy 10 x 10 cm Estéril c/100")
        #expect(GeneratedName.product(base: "Cepillo dental", info: ProductInfo(brandName: "Colgate")) == "Cepillo dental Colgate")
    }
}
