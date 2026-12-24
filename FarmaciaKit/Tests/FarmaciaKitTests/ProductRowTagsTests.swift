import Foundation
import Testing
@testable import FarmaciaKit

// The tag chips under a row's name and the barcode's bold tail (board `Productos.dc.html`).
struct ProductRowTagsTests {
    @Test func aNonMedicineShowsSizeSterileAndPieces() {
        let tags = ProductRowTags.make(.init(baseName: "Gasa", size: "10x10 cm", isSterile: true, pieces: 10))
        #expect(tags == ProductRowTags(title: "Gasa", tags: ["10x10 cm", "Estéril", "10 pz"]))
    }

    @Test func sterileFalseAndNoPiecesAreLeftOut() {
        let tags = ProductRowTags.make(.init(baseName: "Gasa", size: "7.5x5 cm", isSterile: false, pieces: nil))
        #expect(tags?.tags == ["7.5x5 cm"])
    }

    private func medicine(name: String, generated: String?, form: String = "TABLET", presentation: String? = nil,
                          _ ingredients: [(String, Double?, String?)]) -> ProductRowTags? {
        ProductRowTags.make(.init(
            baseName: nil, presentation: presentation, name: name, generatedName: generated,
            medication: MedicationDefinitionSummary(
                id: "m", name: "", form: form, route: "ORAL", strength: "",
                ingredients: ingredients.map { .init(name: $0.0, concentrationValue: $0.1, concentrationUnit: $0.2) })))
    }

    // Board Main, "combinado": the title lists the ingredients in order and one dose tag follows the same order.
    @Test func aCombinedMedicineListsItsIngredientsAndOneDoseTag() {
        let name = "Paracetamol/Cafeína 500mg/65mg Tableta"
        #expect(medicine(name: name, generated: name, presentation: "Tableta 500mg/65mg — Caja c/20 tabletas",
                         [("Paracetamol", 500, "mg"), ("Cafeína", 65, "mg")])
                == ProductRowTags(title: "Paracetamol + Cafeína", tags: ["500 mg + 65 mg", "Caja c/20 tabletas"]))
    }

    @Test func theFormIsItsOwnTagWhenThePackageDoesNotSayIt() {
        let name = "Ambroxol 15mg/5 mL Jarabe"
        #expect(medicine(name: name, generated: name, form: "SYRUP", presentation: "Jarabe 15mg/5 mL — Frasco 120ml",
                         [("Ambroxol", 15, "mg/5 mL")])?.tags == ["15 mg/5 mL", "Jarabe", "Frasco 120ml"])
    }

    @Test func withoutAPackageTheFormIsStillShown() {
        let name = "Latanoprost 0.005% Gotas"
        #expect(medicine(name: name, generated: name, form: "DROPS", presentation: "Gotas 0.005%",
                         [("Latanoprost", 0.005, "%")])?.tags == ["0.005%", "Gotas"])
    }

    // Migrated and hand-typed names carry the brand and the count, which the definition doesn't have.
    @Test func aNameThatIsNotTheGeneratedOneStaysWhole() {
        #expect(medicine(name: "Atorvastatina 40 mg 20 Tab", generated: "Atorvastatina 40mg Tableta",
                         [("Atorvastatina", 40, "mg")]) == nil)
        #expect(medicine(name: "Flanax 550 mg", generated: nil, [("Naproxeno", 550, "mg")]) == nil)
    }

    @Test func aDoseMissingForOneIngredientKeepsTheWholeName() {
        let name = "A/B 5mg Tableta"
        #expect(medicine(name: name, generated: name, [("A", 5, "mg"), ("B", nil, nil)]) == nil)
    }

    @Test func aMigratedWholeNameHasNoTagsSoTheViewShowsTheFullName() {
        #expect(ProductRowTags.make(.init(baseName: nil, size: "10x10 cm")) == nil)
        #expect(ProductRowTags.make(.init(baseName: "  ", pieces: 10)) == nil)
        #expect(ProductRowTags.make(.init(baseName: "Gasa")) == nil)   // a base with nothing to tag
    }
}

// The saved catalog keeps what the chips need, so a row reads the same offline.
struct ProductRowTagsCacheTests {
    @Test func theFieldsComeBackAsSaved() {
        let name = "Paracetamol 500mg Tableta"
        let input = ProductRowTags.Input(
            baseName: nil, presentation: "Tableta 500mg — Caja c/10 tabletas", name: name, generatedName: name,
            medication: MedicationDefinitionSummary(id: "m", name: "", form: "TABLET", route: "ORAL", strength: "500mg",
                ingredients: [.init(name: "Paracetamol", concentrationValue: 500, concentrationUnit: "mg")]))
        #expect(ProductRowTags.Input(cacheData: input.cacheData) == input)
    }

    @Test func aNameThatStaysWholeSavesNothing() {
        #expect(ProductRowTags.Input(baseName: nil, size: "10x10 cm", name: "Gasa 10x10").cacheData == nil)
        #expect(ProductRowTags.Input(cacheData: nil) == nil)
        #expect(ProductRowTags.Input(cacheData: Data("{".utf8)) == nil)
    }
}

struct BarcodeTailTests {
    @Test func lastFiveDigitsAreTheTail() {
        #expect(BarcodeTail.split("7503003406051") == BarcodeTail(head: "75030034", tail: "06051"))
    }

    @Test func aShortCodeIsAllTail() {
        #expect(BarcodeTail.split("1234") == BarcodeTail(head: "", tail: "1234"))
    }
}

struct StoreShortNameTests {
    @Test func dropsTheLeadingFarmacia() {
        #expect(StoreShortName.of("Farmacia Lolita") == "Lolita")
        #expect(StoreShortName.of("farmacia dev ops") == "dev ops")
    }

    @Test func otherNamesStayAsTheyAre() {
        #expect(StoreShortName.of("Oriente") == "Oriente")
        #expect(StoreShortName.of("Oriente local") == "Oriente local")
    }

    @Test func aNameThatIsOnlyFarmaciaIsKept() {
        #expect(StoreShortName.of("Farmacia") == "Farmacia")
        #expect(StoreShortName.of("  ") == "")
    }
}
