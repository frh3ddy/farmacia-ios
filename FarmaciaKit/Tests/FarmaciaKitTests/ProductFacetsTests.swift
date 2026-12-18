import Foundation
import Testing
@testable import FarmaciaKit

// GET /products/facets (farmacia-ops, feature/product-facets): options with counts for the Filtros sheet and the category grid.
struct ProductFacetsTests {
    private let json = #"""
    { "success": true, "data": {
      "categories": [ { "id": "c1", "name": "Curación", "count": 2, "subcategories": [ { "id": "s1", "name": "Gasas y vendas", "count": 2 } ] },
                      { "id": "c2", "name": "Medicamentos", "count": 8, "subcategories": [] } ],
      "suppliers": [ { "id": "u1", "name": "Nadro", "count": 5 } ],
      "attributes": [ { "key": "Forma", "values": [ { "value": "Tabletas", "count": 4 } ] } ] } }
    """#

    @Test func decodesTheEnvelope() throws {
        let facets = try JSONDecoder().decode(ProductFacetsResponse.self, from: Data(json.utf8)).data
        #expect(facets.categories.map(\.name) == ["Curación", "Medicamentos"])
        #expect(facets.categories[0].subcategories.first?.count == 2)
        #expect(facets.suppliers?.first?.name == "Nadro")
        #expect(facets.attributes.first?.values.first?.value == "Tabletas")
    }

    @Test func aCashierGetsNoSuppliers() throws {
        let cashier = #"{ "success": true, "data": { "categories": [], "attributes": [] } }"#
        let facets = try JSONDecoder().decode(ProductFacetsResponse.self, from: Data(cashier.utf8)).data
        #expect(facets.suppliers == nil)
    }

    @Test func theSelectionBuildsTheQueryParamsOpsDefined() {
        var selection = FacetSelection()
        selection.categoryId = "c1"
        selection.subcategoryId = "s1"
        selection.supplierId = "u1"
        selection.attributes = [FacetSelection.Attribute(key: "Forma", value: "Tabletas"), .init(key: "Estéril", value: "Sí")]
        let items = selection.queryItems
        #expect(items.filter { $0.name == "attr" }.map(\.value) == ["Forma:Tabletas", "Estéril:Sí"])
        #expect(items.first { $0.name == "categoryId" }?.value == "c1")
        #expect(items.first { $0.name == "subcategoryId" }?.value == "s1")
        #expect(items.first { $0.name == "supplierId" }?.value == "u1")
        #expect(FacetSelection().queryItems.isEmpty)
        #expect(FacetSelection().isEmpty)
        #expect(!selection.isEmpty)
    }

    @Test func pickingAnotherCategoryDropsTheOldSubcategoryAndAttributes() {
        var selection = FacetSelection(categoryId: "c1", subcategoryId: "s1", attributes: [.init(key: "Forma", value: "Tabletas")])
        selection.selectCategory("c2")
        #expect(selection.categoryId == "c2")
        #expect(selection.subcategoryId == nil)
        #expect(selection.attributes.isEmpty)
    }
}

struct ProductListQueryFacetsTests {
    @Test func facetsRideAlongInTheListParams() {
        let query = ProductListQuery(locationId: "L1", search: "gasa", filter: nil,
                                     facets: FacetSelection(categoryId: "c1", subcategoryId: "s1", supplierId: "u1"))
        let params = query.params(page: 1, limit: 50)
        #expect(params["categoryId"] == "c1")
        #expect(params["subcategoryId"] == "s1")
        #expect(params["supplierId"] == "u1")
        #expect(params["search"] == "gasa")
    }

    @Test func aFacetMeansItIsNotThePlainCatalog() {
        #expect(ProductListQuery(locationId: "L1", search: nil).isCatalog)
        #expect(!ProductListQuery(locationId: "L1", search: nil, filter: nil, facets: FacetSelection(categoryId: "c1")).isCatalog)
    }

    @Test func noFacetsAddNoParams() {
        let params = ProductListQuery(locationId: "L1", search: nil).params(page: 1, limit: 50)
        #expect(params["categoryId"] == nil && params["supplierId"] == nil)
    }

    @Test func repeatedAttributesTravelAsExtraQueryItems() {
        let query = ProductListQuery(locationId: "L1", search: nil, filter: nil,
                                     facets: FacetSelection(attributes: [.init(key: "Forma", value: "Tabletas")]))
        #expect(query.extraQueryItems.map(\.value) == ["Forma:Tabletas"])
        #expect(!query.isCatalog)
    }
}

struct ProductsScreenFacetsTests {
    @Test func aFacetAloneOpensAList() {
        let q = ProductsScreen.query(locationId: "L1", search: "", filter: nil, facets: FacetSelection(categoryId: "c1"))
        #expect(q?.facets.categoryId == "c1")
    }

    @Test func noSearchNoFilterNoFacetIsTheStartScreen() {
        #expect(ProductsScreen.query(locationId: "L1", search: "", filter: nil, facets: FacetSelection()) == nil)
    }
}

struct FacetResultCountTests {
    private func facets() throws -> ProductFacets {
        let json = """
        {"success":true,"data":{"categories":[
          {"id":"a","name":"A","count":10,"subcategories":[{"id":"a1","name":"A1","count":4},{"id":"a2","name":"A2","count":6}]},
          {"id":"b","name":"B","count":5,"subcategories":[]}],
         "attributes":[]}}
        """
        return try JSONDecoder().decode(ProductFacetsResponse.self, from: Data(json.utf8)).data
    }

    @Test func noPickCountsEveryCategory() throws {
        #expect(try facets().resultCount(FacetSelection()) == 15)
    }

    @Test func aCategoryCountsOnlyItself() throws {
        var pick = FacetSelection(); pick.selectCategory("a")
        #expect(try facets().resultCount(pick) == 10)
    }

    @Test func aSubcategoryCountsOnlyItself() throws {
        var pick = FacetSelection(); pick.selectCategory("a"); pick.subcategoryId = "a2"
        #expect(try facets().resultCount(pick) == 6)
    }
}
