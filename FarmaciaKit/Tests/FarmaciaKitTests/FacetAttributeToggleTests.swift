import Testing
@testable import FarmaciaKit

struct FacetAttributeToggleTests {
    @Test func togglingAddsThenRemovesAnAttribute() {
        var selection = FacetSelection()
        selection.toggleAttribute(key: "Forma", value: "Tabletas")
        #expect(selection.hasAttribute(key: "Forma", value: "Tabletas"))
        #expect(selection.queryItems == [.init(name: "attr", value: "Forma:Tabletas")])
        selection.toggleAttribute(key: "Forma", value: "Tabletas")
        #expect(selection.attributes.isEmpty)
        #expect(selection.isEmpty)
    }

    @Test func twoValuesOfOneKeyAndAnotherKeyAllStay() {
        var selection = FacetSelection()
        selection.toggleAttribute(key: "Forma", value: "Tabletas")
        selection.toggleAttribute(key: "Forma", value: "Jarabe")
        selection.toggleAttribute(key: "Estéril", value: "Sí")
        #expect(selection.queryItems.map(\.value) == ["Forma:Tabletas", "Forma:Jarabe", "Estéril:Sí"])
    }

    @Test func matchingIgnoresCaseLikeTheServer() {
        var selection = FacetSelection()
        selection.toggleAttribute(key: "Forma", value: "Tabletas")
        selection.toggleAttribute(key: "forma", value: "tabletas")
        #expect(selection.attributes.isEmpty)
    }
}
