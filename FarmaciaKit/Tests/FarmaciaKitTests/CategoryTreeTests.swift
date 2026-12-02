import Foundation
import Testing
@testable import FarmaciaKit

/// GET /products/categories is flat; `parentId` makes the category → subcategory pickers.
struct CategoryTreeTests {
    let tree = CategoryTree([
        ProductCategory(id: "cur", name: "Curación", parentId: nil),
        ProductCategory(id: "gasas", name: "Gasas", parentId: "cur"),
        ProductCategory(id: "vendas", name: "Vendas", parentId: "cur"),
        ProductCategory(id: "med", name: "Medicamentos", parentId: nil),
        ProductCategory(id: "lost", name: "Huérfana", parentId: "gone"),
    ])

    @Test("given a flat list, should make top-level categories with their subcategories, in the API's order")
    func builds() {
        #expect(tree.categories.map(\.id) == ["cur", "med", "lost"])
        #expect(tree.subcategories(of: "cur").map(\.name) == ["Gasas", "Vendas"])
        #expect(tree.subcategories(of: "med").isEmpty)
    }

    @Test("given a subcategory id, the pickers should show its category and it")
    func selectsSub() {
        #expect(tree.selection(for: "vendas") == CategoryTree.Selection(category: "cur", subcategory: "vendas"))
    }

    @Test("given a top-level id, the pickers should show it with no subcategory")
    func selectsTop() {
        #expect(tree.selection(for: "med") == CategoryTree.Selection(category: "med", subcategory: nil))
    }

    @Test("given no category, or one not in the list, should select nothing", arguments: [nil, "", "unknown"])
    func selectsNothing(id: String?) {
        #expect(tree.selection(for: id) == CategoryTree.Selection(category: nil, subcategory: nil))
    }

    @Test("given the API's JSON, should decode the list under `categories`")
    func decodes() throws {
        let json = #"{"success":true,"categories":[{"id":"a","name":"A","parentId":null,"symptomKeywords":[]},{"id":"b","name":"B","parentId":"a"}]}"#
        let response = try JSONDecoder().decode(ProductCategoriesResponse.self, from: Data(json.utf8))
        #expect(CategoryTree(response.categories).subcategories(of: "a").map(\.id) == ["b"])
    }
}
