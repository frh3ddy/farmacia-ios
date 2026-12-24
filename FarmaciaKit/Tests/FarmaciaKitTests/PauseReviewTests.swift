import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Sugerencias para pausar")
struct PauseReviewTests {
    private func page(_ page: Int = 1, total: Int = 729, pages: Int = 15) throws -> PauseSuggestionPage {
        let json = #"""
        {"success":true,"data":[
          {"product":{"id":"p1","name":"Kener"},"kind":"EQUIVALENT_SELLING","lastSoldAt":null,"unitsInWindow":0,"daysAtZero":30,"stockOuts":1,"equivalent":{"id":"p9","name":"Genfar","unitsSince":14}},
          {"product":{"id":"p2","name":"Ketorolaco"},"kind":"NO_SALES_AT_ZERO","lastSoldAt":null,"unitsInWindow":0,"daysAtZero":120,"stockOuts":0,"equivalent":null},
          {"product":{"id":"p3","name":"Crema"},"kind":"SLOW_WITH_STOCKOUTS","lastSoldAt":null,"unitsInWindow":2,"daysAtZero":45,"stockOuts":3,"equivalent":null},
          {"product":{"id":"p4","name":"Futuro"},"kind":"SOMETHING_NEW","lastSoldAt":null,"unitsInWindow":2,"daysAtZero":45,"stockOuts":3,"equivalent":null}],
          "count":4,"page":\#(page),"limit":50,"totalCount":\#(total),"totalPages":\#(pages),"hasMore":true,"windowDays":60}
        """#
        return try JSONDecoder().decode(PauseSuggestionPage.self, from: Data(json.utf8))
    }

    @Test("given a page, should group it by kind in the server's order and skip a kind it doesn't know")
    func sections() throws {
        let sections = try page().sections
        #expect(sections.map(\.title) == ["Otro producto se vende en su lugar", "En cero y nadie lo compra", "Se vende poco y se agota"])
        #expect(sections.map { $0.items.map(\.product.id) } == [["p1"], ["p2"], ["p3"]])
        #expect(try page().windowDays == 60)
    }

    @Test("given an equivalent, should be paused one by one: the bulk pause can't name a replacement")
    func selectable() throws {
        #expect(try page().selectable.map(\.product.id) == ["p2", "p3"])
    }

    @Test("given the total, should say how many are left and the page")
    func totalLine() throws {
        #expect(try page(2).totalLine == "729 por revisar · página 2 de 15")
        #expect(try page(1, total: 3, pages: 1).totalLine == "3 por revisar")
    }

    @Test("given a page past the end (the server sends no rows and a total of 0), should step back one page")
    func emptiedPage() throws {
        func empty(_ page: Int) throws -> PauseSuggestionPage {
            try JSONDecoder().decode(PauseSuggestionPage.self, from: Data(#"{"success":true,"data":[],"count":0,"page":\#(page),"limit":50,"totalCount":0,"totalPages":0,"hasMore":false,"windowDays":90}"#.utf8))
        }
        #expect(try empty(15).pageToReload == 14)
        #expect(try empty(1).pageToReload == nil)
        #expect(try page(3).pageToReload == nil)
    }

    @Test("given a selection, should send what the API expects")
    func requests() throws {
        let items = try page().selectable
        func json(_ v: some Encodable) throws -> String {
            let e = JSONEncoder(); e.outputFormatting = .sortedKeys
            return String(decoding: try e.encode(v), as: UTF8.self)
        }
        #expect(try json(BulkPauseRequest(locationId: "l", items: items, reason: .slowMover)) == #"{"locationId":"l","productIds":["p2","p3"],"reason":"SLOW_MOVER"}"#)
        #expect(try json(DismissSuggestionsRequest(locationId: "l", items: items)) == #"{"items":[{"kind":"NO_SALES_AT_ZERO","productId":"p2"},{"kind":"SLOW_WITH_STOCKOUTS","productId":"p3"}],"locationId":"l"}"#)
        #expect(BulkPauseRequest.reasons == [.slowMover, .supplierUnavailable, .other])
    }
}
