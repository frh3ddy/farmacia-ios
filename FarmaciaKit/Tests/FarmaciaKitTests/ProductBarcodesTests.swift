import Foundation
import Testing
@testable import FarmaciaKit

/// Editar's "Códigos de barras" (S38 slice 3): GET/PUT /products/:id/barcodes.
struct ProductBarcodesTests {
    static let json = #"""
    {"success":true,"data":{
      "main":{"code":"7503003406051","since":"2026-09-04T18:00:00.000Z"},
      "extra":[{"code":"7503003406068","since":"2026-10-01T05:30:00.000Z","retiredAt":null}],
      "retired":[{"code":"7503003406075","since":"2026-03-02T18:00:00.000Z","retiredAt":"2026-11-23T18:00:00.000Z"}]}}
    """#

    func draft() throws -> BarcodeEditDraft {
        BarcodeEditDraft(try JSONDecoder().decode(ProductBarcodesResponse.self, from: Data(Self.json.utf8)).data)
    }

    /// Noon in Mexico City (18:00 UTC).
    func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = DateComponents(); c.year = y; c.month = m; c.day = d; c.hour = 18
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: c)!
    }

    // MARK: Models

    @Test("given the API's GET, should decode main, extra and retired with their dates")
    func decodes() throws {
        let codes = try JSONDecoder().decode(ProductBarcodesResponse.self, from: Data(Self.json.utf8)).data
        #expect(codes.main?.code == "7503003406051")
        #expect(codes.extra.map(\.code) == ["7503003406068"])
        #expect(codes.retired.first?.retiredAt == "2026-11-23T18:00:00.000Z")
    }

    @Test("given a product with no main code, the PUT body should still send main as null (the API wants all three keys)")
    func encodesNullMain() throws {
        let body = ProductBarcodesRequest(main: nil, extra: ["7503003406068"], retired: [])
        let text = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        #expect(text.contains(#""main":null"#))
        #expect(text.contains(#""retired":[]"#))
    }

    @Test("given a product row's barcodes, should round-trip through the cache's data, and none should store nothing")
    func cacheData() {
        let codes = [ProductBarcode(code: "7503003406068", kind: "EXTRA"), ProductBarcode(code: "7503003406075", kind: "RETIRED")]
        #expect(ProductBarcode.decode(cacheData: ProductBarcode.cacheData(codes)) == codes)
        #expect(ProductBarcode.cacheData([]) == nil)
        #expect(ProductBarcode.decode(cacheData: nil) == [])
    }

    // MARK: Draft

    @Test("given the GET, should list main, extra, retired with their tags, and not be dirty")
    func starts() throws {
        let d = try draft()
        #expect(d.rows.map(\.code) == ["7503003406051", "7503003406068", "7503003406075"])
        #expect(d.rows.map { BarcodeEditDraft.tag($0.role) } == ["PRINCIPAL", "ADICIONAL", "YA NO LLEGA"])
        #expect(!d.isDirty)
        #expect(d.body == ProductBarcodesRequest(main: "7503003406051", extra: ["7503003406068"], retired: ["7503003406075"]))
    }

    @Test("given dates, the meta line should say since when, in the store's day; retired says it still scans")
    func meta() throws {
        let d = try draft()
        #expect(BarcodeEditDraft.meta(d.rows[0]) == "Desde 4 sep 2026")
        // 05:30 UTC on Oct 1 is still Sep 30 in Mexico City.
        #expect(BarcodeEditDraft.meta(d.rows[1]) == "Desde 30 sep 2026")
        #expect(BarcodeEditDraft.meta(d.rows[2]) == "Sigue escaneando lo que queda en anaquel · desde 23 nov 2026")
    }

    @Test("given an extra code, Hacer principal should swap it with the main, which becomes extra")
    func makeMain() throws {
        var d = try draft()
        d.makeMain("7503003406068")
        #expect(d.body == ProductBarcodesRequest(main: "7503003406068", extra: ["7503003406051"], retired: ["7503003406075"]))
        #expect(d.isDirty)
    }

    @Test("given a retired code made main, it should leave the retired list")
    func makeRetiredMain() throws {
        var d = try draft()
        d.makeMain("7503003406075")
        #expect(d.body == ProductBarcodesRequest(main: "7503003406075", extra: ["7503003406068", "7503003406051"], retired: []))
    }

    @Test("given an extra code, Ya no llega should retire it dated today; the main can't be retired")
    func retire() throws {
        var d = try draft()
        d.retire("7503003406068", now: day(2026, 12, 3))
        d.retire("7503003406051", now: day(2026, 12, 3))
        #expect(d.body == ProductBarcodesRequest(main: "7503003406051", extra: [], retired: ["7503003406075", "7503003406068"]))
        #expect(BarcodeEditDraft.meta(d.rows[2]) == "Sigue escaneando lo que queda en anaquel · desde 3 dic 2026")
    }

    @Test("given a code that isn't the main, Quitar should drop it; the main stays")
    func remove() throws {
        var d = try draft()
        d.remove("7503003406075")
        d.remove("7503003406051")
        #expect(d.body == ProductBarcodesRequest(main: "7503003406051", extra: ["7503003406068"], retired: []))
    }

    @Test("given the only code, its row should say it's the only one and offer no actions")
    func onlyOne() {
        let d = BarcodeEditDraft(ProductBarcodes(main: .init(code: "7503003406051", since: "2026-09-04T18:00:00Z", retiredAt: nil),
                                                 extra: [], retired: []))
        let actions = d.actions(for: d.rows[0])
        #expect(actions == BarcodeEditDraft.Actions(canMakeMain: false, canRetire: false, canRemove: false,
                                                    note: "Es el único código. Agrega otro para cambiarlo."))
    }

    @Test("given several codes, actions follow the board: main none, extra all three, retired main and remove")
    func actions() throws {
        let d = try draft()
        #expect(d.actions(for: d.rows[0]) == .init(canMakeMain: false, canRetire: false, canRemove: false, note: nil))
        #expect(d.actions(for: d.rows[1]) == .init(canMakeMain: true, canRetire: true, canRemove: true, note: nil))
        #expect(d.actions(for: d.rows[2]) == .init(canMakeMain: true, canRetire: false, canRemove: true, note: nil))
    }

    @Test("given a new code as the new presentation (the default), it becomes main and the old main is retired")
    func addNewPresentation() throws {
        var d = try draft()
        d.add("7503003406099", asNewPresentation: true, now: day(2026, 12, 3))
        #expect(d.body == ProductBarcodesRequest(main: "7503003406099", extra: ["7503003406068"],
                                                 retired: ["7503003406075", "7503003406051"]))
        #expect(BarcodeEditDraft.meta(d.rows[0]) == "Desde 3 dic 2026")
    }

    @Test("given a new code that isn't a new presentation, it becomes extra")
    func addExtra() throws {
        var d = try draft()
        d.add("7503003406099", asNewPresentation: false, now: day(2026, 12, 3))
        #expect(d.body == ProductBarcodesRequest(main: "7503003406051", extra: ["7503003406068", "7503003406099"],
                                                 retired: ["7503003406075"]))
    }

    @Test("given a product with no codes, a new code becomes main either way")
    func addFirst() {
        var d = BarcodeEditDraft(ProductBarcodes(main: nil, extra: [], retired: []))
        d.add("75030034", asNewPresentation: false, now: day(2026, 12, 3))
        #expect(d.body == ProductBarcodesRequest(main: "75030034", extra: [], retired: []))
    }

    @Test("given a 0 plus 13 digits, it should be added as the 13")
    func addPadded() throws {
        var d = try draft()
        d.add("07503003406099", asNewPresentation: false, now: day(2026, 12, 3))
        #expect(d.body.extra.last == "7503003406099")
    }

    @Test("given what's typed, the new code check should wait, refuse or be ready",
          arguments: [
              ("", BarcodeEditDraft.NewCode.incomplete),
              ("7503", .incomplete),
              ("750300340", .incomplete),
              ("ABC-123", .refused("El código de barras debe tener 8, 12, 13 o 14 dígitos")),
              ("750300340609912", .refused("El código de barras debe tener 8, 12, 13 o 14 dígitos")),
              ("7503003406068", .refused("Ese código ya está en este producto")),
              ("07503003406051", .refused("Ese código ya está en este producto")),
              ("7503003406099", .ready("7503003406099")),
              ("07503003406099", .ready("7503003406099")),
              ("75030034", .ready("75030034")),
          ])
    func newCode(typed: String, expected: BarcodeEditDraft.NewCode) throws {
        #expect(try draft().newCode(typed) == expected)
    }

    // MARK: Taken code

    let me = TakenCode.Candidate(id: "me", name: "Gasa 10x10 c/10", createdAt: nil)
    let other = TakenCode.Candidate(id: "q", name: "Gasa 10x10 c/10 Quirmex", createdAt: Date(timeIntervalSince1970: 1_795_111_200)) // 2026-11-19 12:00 MX

    @Test("given the scan's exact rows, the owner should be another product's, never this one's")
    func owner() {
        #expect(TakenCode.owner(of: [me, other], exactMatch: true, thisProductId: "me") == other)
        #expect(TakenCode.owner(of: [me], exactMatch: true, thisProductId: "me") == nil)
    }

    @Test("given a fuzzy fallback (no exact match), nobody owns the code")
    func fuzzy() {
        #expect(TakenCode.owner(of: [other], exactMatch: false, thisProductId: "me") == nil)
        #expect(TakenCode.owner(of: [other], exactMatch: nil, thisProductId: "me") == nil)
    }

    @Test("given no owner, the code is free with the board's line")
    func free() {
        #expect(TakenCode.make(owner: nil, stock: [], now: day(2026, 12, 3)) == .free)
        #expect(TakenCode.freeText == "No está en el catálogo · se agregará a este producto")
    }

    @Test("given an owner with stock, should name it, its stock per store and when it was created")
    func taken() {
        let stock = [StoreStock(locationId: "o", locationName: "Oriente", quantity: 12),
                     StoreStock(locationId: "c", locationName: "Centro", quantity: 0)]
        #expect(TakenCode.make(owner: other, stock: stock, now: day(2026, 12, 3))
                == .taken(title: "Este código ya es de otro producto",
                          detail: "«Gasa 10x10 c/10 Quirmex» · 12 uds en Oriente · creado el 19 nov"))
    }

    @Test("given an owner with no stock and no date, should say 0 uds and no date")
    func takenEmpty() {
        let owner = TakenCode.Candidate(id: "q", name: "Gasa", createdAt: nil)
        #expect(TakenCode.make(owner: owner, stock: [StoreStock(locationId: "a", locationName: "A", quantity: 0)], now: day(2026, 12, 3))
                == .taken(title: "Este código ya es de otro producto", detail: "«Gasa» · 0 uds"))
    }

    @Test("given the PUT's answer, the product row's codes should be the extra and retired ones (the main is gtin)")
    func rowCodes() throws {
        let codes = try JSONDecoder().decode(ProductBarcodesResponse.self, from: Data(Self.json.utf8)).data
        #expect(codes.rowCodes == [ProductBarcode(code: "7503003406068", kind: "EXTRA"),
                                   ProductBarcode(code: "7503003406075", kind: "RETIRED")])
    }
}
