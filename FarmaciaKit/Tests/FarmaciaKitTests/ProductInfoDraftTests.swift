import Foundation
import Testing
@testable import FarmaciaKit

/// S38 slice 5: Información del producto (marca, medida, estéril, piezas) and the name built from parts, in the
/// PATCH body the way farmacia-ops `product-info` takes them.
struct ProductInfoDraftTests {
    static func draft(info: ProductInfo = ProductInfo(), supportsInfo: Bool = true) -> ProductEditDraft {
        ProductEditDraft(name: "Gasa 10x10 c/10", description: nil, categoryId: nil, sku: "G1", gtin: nil,
                         info: info, supportsInfo: supportsInfo)
    }

    static let gauze = ProductInfo(brandName: "Quirmex", size: "10x10 cm", isSterile: true, pieces: 10,
                                   nameMode: .whole, baseName: "", nameParts: [])

    private func json(_ body: ProductEditDraft.Body) throws -> NSDictionary {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as! NSDictionary
    }

    // MARK: The built name

    @Test("given every part, should build base, marca, medida, Estéril and c/piezas in the server's order")
    func buildsInOrder() {
        #expect(ProductNameParts.build(base: "Gasa", parts: Set(NamePart.allCases), brandName: "Quirmex",
                                       size: "10x10 cm", isSterile: true, pieces: 10) == "Gasa Quirmex 10x10 cm Estéril c/10")
    }

    @Test("given a chosen part with no value, should leave it out")
    func leavesOutEmptyParts() {
        #expect(ProductNameParts.build(base: "Gasa", parts: Set(NamePart.allCases), brandName: " ",
                                       size: "", isSterile: false, pieces: nil) == "Gasa")
    }

    @Test("given only some parts chosen, should include only those")
    func onlyChosen() {
        #expect(ProductNameParts.build(base: "Gasa", parts: [.pieces, .size], brandName: "Quirmex",
                                       size: "10x10 cm", isSterile: true, pieces: 10) == "Gasa 10x10 cm c/10")
    }

    // MARK: The PATCH body

    @Test("given nothing changed, should send nothing")
    func untouched() {
        let d = Self.draft(info: Self.gauze)
        #expect(d.body == .init())
        #expect(!d.isDirty)
    }

    @Test("given a new marca, should send labName; given it cleared, labId ''")
    func marca() throws {
        var d = Self.draft(info: Self.gauze)
        d.info.brandName = "  Bayer "
        #expect(try json(d.body) == ["labName": "Bayer"])
        d.info.brandName = ""
        #expect(try json(d.body) == ["labId": ""])
        d = Self.draft()
        d.info.brandName = ""
        #expect(d.body == .init())
    }

    @Test("given a new medida, should send size; given it cleared, ''")
    func size() throws {
        var d = Self.draft(info: Self.gauze)
        d.info.size = "5x5 cm"
        #expect(try json(d.body) == ["size": "5x5 cm"])
        d.info.size = ""
        #expect(try json(d.body) == ["size": ""])
    }

    @Test("given estéril toggled, should send isSterile only when it changed")
    func sterile() throws {
        var d = Self.draft(info: Self.gauze)
        d.info.isSterile = false
        #expect(try json(d.body) == ["isSterile": false])
        d.info.isSterile = true
        #expect(d.body == .init())
    }

    @Test("given piezas typed, should send the number")
    func pieces() throws {
        var d = Self.draft(info: Self.gauze)
        d.piecesText = "12"
        #expect(try json(d.body) == ["pieces": 12])
        #expect(d.piecesError == nil)
    }

    @Test("given piezas that aren't a positive whole number, or removed, should refuse in the API's words",
          arguments: ["0", "-3", "1.5", "abc", ""])
    func badPieces(text: String) {
        var d = Self.draft(info: Self.gauze)
        d.piecesText = text
        #expect(d.piecesError == "Las piezas deben ser un número entero mayor que cero")
        #expect(!d.canSave)
    }

    @Test("given a product with no piezas and the field empty, should be fine")
    func noPiecesOk() {
        let d = Self.draft()
        #expect(d.piecesError == nil)
        #expect(d.body == .init())
    }

    @Test("given a medication, should not send or allow product info")
    func medication() {
        var d = Self.draft(info: Self.gauze, supportsInfo: false)
        d.info.brandName = "Bayer"
        d.info.size = "x"
        d.info.nameMode = .parts
        d.info.baseName = "Gasa"
        d.piecesText = "99"
        #expect(d.body == .init())
        #expect(!d.allowsParts)
    }

    // MARK: Name mode

    @Test("given a switch to Por partes, should send nameMode, baseName and nameParts, never name or useGeneratedName")
    func switchToParts() throws {
        var d = Self.draft(info: Self.gauze)
        d.info.nameMode = .parts
        d.info.baseName = "Gasa"
        d.info.nameParts = [.size, .pieces, .brand]
        d.name = "Cambiado"
        #expect(try json(d.body) == ["nameMode": "PARTS", "baseName": "Gasa", "nameParts": ["brand", "size", "pieces"]])
        #expect(d.canSave)
    }

    @Test("given Por partes without a base name, should not save")
    func partsNeedBase() {
        var d = Self.draft(info: Self.gauze)
        d.info.nameMode = .parts
        d.info.baseName = "  "
        #expect(!d.canSave)
    }

    @Test("given a product already Por partes, should send only what changed and never the name")
    func staysParts() throws {
        var info = Self.gauze
        info.nameMode = .parts
        info.baseName = "Gasa"
        info.nameParts = [.size]
        var d = Self.draft(info: info)
        #expect(d.body == .init())
        d.info.baseName = "Venda"
        d.name = "otro"
        #expect(try json(d.body) == ["baseName": "Venda"])
        d.info.nameParts = [.size, .sterile]
        #expect(try json(d.body) == ["baseName": "Venda", "nameParts": ["size", "sterile"]])
    }

    @Test("given a switch back to Completo, should send nameMode WHOLE together with the name")
    func backToWhole() throws {
        var info = Self.gauze
        info.nameMode = .parts
        info.baseName = "Gasa"
        info.nameParts = [.size]
        var d = Self.draft(info: info)
        d.info.nameMode = .whole
        #expect(try json(d.body) == ["nameMode": "WHOLE", "name": "Gasa 10x10 c/10"])
        d.name = "Gasa estéril 10x10"
        #expect(try json(d.body) == ["nameMode": "WHOLE", "name": "Gasa estéril 10x10"])
        d.name = " "
        #expect(!d.canSave)
    }

    @Test("given the built-name preview, should follow the draft's current values")
    func preview() {
        var d = Self.draft(info: Self.gauze)
        d.info.baseName = "Gasa"
        d.info.nameParts = [.brand, .pieces]
        #expect(d.builtName == "Gasa Quirmex c/10")
        d.piecesText = "20"
        #expect(d.builtName == "Gasa Quirmex c/20")
    }
}
