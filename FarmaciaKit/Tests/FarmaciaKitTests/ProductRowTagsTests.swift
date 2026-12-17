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

    @Test func aMedicineShowsStrengthFormAndPresentation() {
        let tags = ProductRowTags.make(.init(baseName: "Aspirina", strength: "500 mg", form: "Efervescente", presentation: "10 tab"))
        #expect(tags == ProductRowTags(title: "Aspirina", tags: ["500 mg", "Efervescente", "10 tab"]))
    }

    @Test func withoutPresentationTheLaboratoryTakesItsPlace() {
        let tags = ProductRowTags.make(.init(baseName: "Clonixinato de lisina", strength: "100 mg", form: "Inyectable", laboratory: "Doltrix"))
        #expect(tags?.tags == ["100 mg", "Inyectable", "Doltrix"])
    }

    @Test func atMostThreeTags() {
        let tags = ProductRowTags.make(.init(baseName: "X", strength: "5 mg", form: "Tabletas", presentation: "20 tab", laboratory: "Lab"))
        #expect(tags?.tags.count == 3)
    }

    @Test func aMigratedWholeNameHasNoTagsSoTheViewShowsTheFullName() {
        #expect(ProductRowTags.make(.init(baseName: nil, size: "10x10 cm")) == nil)
        #expect(ProductRowTags.make(.init(baseName: "  ", pieces: 10)) == nil)
        #expect(ProductRowTags.make(.init(baseName: "Gasa")) == nil)   // a base with nothing to tag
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
