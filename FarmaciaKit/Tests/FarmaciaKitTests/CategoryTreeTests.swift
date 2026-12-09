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

    @Test("given a new category from POST /products/categories, should add it at the top level and select it")
    func addsCategory() {
        let added = tree.adding(ProductCategory(id: "bebe", name: "Bebé", parentId: nil))
        #expect(added.categories.map(\.id) == ["cur", "med", "lost", "bebe"])
        #expect(added.selection(for: "bebe") == CategoryTree.Selection(category: "bebe", subcategory: nil))
    }

    @Test("given a new subcategory, should add it under its category and select both")
    func addsSubcategory() {
        let added = tree.adding(ProductCategory(id: "jer", name: "Jeringas", parentId: "cur"))
        #expect(added.subcategories(of: "cur").map(\.id) == ["gasas", "vendas", "jer"])
        #expect(added.selection(for: "jer") == CategoryTree.Selection(category: "cur", subcategory: "jer"))
    }

    @Test("given the API's POST answer, should decode the category under data")
    func decodesCreated() throws {
        let json = #"{"success":true,"data":{"category":{"id":"x","name":"X","parentId":"cur","squareCategoryId":null}}}"#
        let created = try JSONDecoder().decode(CreateCategoryResponse.self, from: Data(json.utf8))
        #expect(created.data.category == ProductCategory(id: "x", name: "X", parentId: "cur"))
    }

    @Test("given a name and parent, the POST body should send them; a top-level one leaves parentId out")
    func createBody() throws {
        let sub = String(decoding: try JSONEncoder().encode(CreateCategoryRequest(name: " Jeringas ", parentId: "cur")), as: UTF8.self)
        #expect(sub.contains(#""name":"Jeringas""#) && sub.contains(#""parentId":"cur""#))
        let top = String(decoding: try JSONEncoder().encode(CreateCategoryRequest(name: "Bebé", parentId: nil)), as: UTF8.self)
        #expect(!top.contains("parentId"))
    }

    @Test("given a subcategory picked, it should be the product's category; else the category; else none")
    func pickedId() {
        #expect(CategoryTree.categoryId(category: "med", subcategory: "anal") == "anal")
        #expect(CategoryTree.categoryId(category: "med", subcategory: "") == "med")
        #expect(CategoryTree.categoryId(category: "", subcategory: "") == nil)
    }

    @Test("given Medicamentos or one of its subcategories, should be a medication category; otherwise not")
    func medication() {
        let tree = CategoryTree([
            ProductCategory(id: "med", name: "medicamentos ", parentId: nil),
            ProductCategory(id: "anal", name: "Analgésicos", parentId: "med"),
            ProductCategory(id: "cur", name: "Curación", parentId: nil),
        ])
        #expect(tree.isMedication("med") && tree.isMedication("anal"))
        #expect(!tree.isMedication("cur") && !tree.isMedication(nil) && !tree.isMedication("gone"))
    }

    @Test("given a subcategory just created under Medicamentos, should be a medication one; a new top-level one should not")
    func addedMedication() {
        let added = tree
            .adding(ProductCategory(id: "jarabes", name: "Jarabes", parentId: "med"))
            .adding(ProductCategory(id: "bebe", name: "Bebé", parentId: nil))
        #expect(added.isMedication("jarabes"))
        #expect(!added.isMedication("bebe"))
    }

    @Test("given a category just created, should pick it with no subcategory; a subcategory keeps its parent picked")
    func picksAfterCreating() {
        let top = ProductCategory(id: "bebe", name: "Bebé", parentId: nil)
        let sub = ProductCategory(id: "jarabes", name: "Jarabes", parentId: "med")
        #expect(CategoryTree.picks(afterCreating: top) == .init(category: "bebe", subcategory: ""))
        #expect(CategoryTree.picks(afterCreating: sub) == .init(category: "med", subcategory: "jarabes"))
    }
}
