import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Purchases (Recepciones)")
struct PurchasesTests {
    private func purchases(_ json: String) throws -> Purchases {
        Purchases(try JSONDecoder().decode(ReceivingSummaryReport.self, from: Data(json.utf8)))
    }

    private func sample() throws -> Purchases {
        try purchases("""
        {"summary":{"totalReceivings":18,"totalQuantity":1725,"totalCost":"51000.50","averageCostPerUnit":"29.57"},
         "bySupplier":[
          {"supplierId":null,"supplierName":"Sin proveedor","receivingCount":2,"totalQuantity":85,"totalCost":"40000"},
          {"supplierId":"m","supplierName":"Marzam","receivingCount":1,"totalQuantity":1,"totalCost":"2750.50"},
          {"supplierId":"n","supplierName":"Nadro","receivingCount":15,"totalQuantity":1639,"totalCost":"8250"}],
         "byProduct":[
          {"productId":"a","productName":"Losartán","receivingCount":1,"totalQuantity":1,"totalCost":"48","averageCost":"48.00"},
          {"productId":"b","productName":"Fórmula","receivingCount":3,"totalQuantity":1024,"totalCost":"50952.50","averageCost":"49.76"}]}
        """)
    }

    @Test("Totals come from the server's summary")
    func totals() throws {
        let sample = try sample()
        #expect(sample.cost == Decimal(string: "51000.50"))
        #expect(sample.pieces == 1725)
        #expect(sample.receivings == 18)
    }

    @Test("Suppliers go from most to least, with the ones without supplier last")
    func supplierOrder() throws {
        let suppliers = try sample().suppliers
        #expect(suppliers.map(\.name) == ["Nadro", "Marzam", "Sin proveedor"])
        #expect(suppliers.map(\.supplierId) == ["n", "m", nil])
    }

    @Test("A supplier's row says how many receivings and pieces")
    func supplierDetail() throws {
        let details = try sample().suppliers.map(\.detail)
        #expect(details == ["15 recepciones · 1,639 pzas", "1 recepción · 1 pza",
                            "2 recepciones · 85 pzas · recibidas sin elegir proveedor"])
    }

    @Test("Bars are measured against the largest cost, wherever it is in the list")
    func shares() throws {
        let shares = try sample().suppliers.map(\.share)
        #expect(shares[2] == 1)
        #expect(abs(shares[0] - 0.20625) < 0.0001)
    }

    @Test("Products go from most to least, with their average cost")
    func products() throws {
        let products = try sample().products
        #expect(products.map(\.name) == ["Fórmula", "Losartán"])
        #expect(products.map(\.detail) == ["3 recepciones · 1,024 pzas a $49.76 en promedio", "1 recepción · 1 pza a $48.00"])
    }

    @Test("Past the first five products, the rest is one line with its cost")
    func rest() throws {
        let rows = (1...7).map {
            #"{"productId":"\#($0)","productName":"P\#($0)","receivingCount":1,"totalQuantity":1,"totalCost":"\#($0 * 10)","averageCost":"1"}"#
        }
        func report(_ count: Int) throws -> Purchases {
            try purchases("""
            {"summary":{"totalReceivings":1,"totalQuantity":1,"totalCost":"1"},"bySupplier":[],"byProduct":[\(rows.prefix(count).joined(separator: ","))]}
            """)
        }
        let seven = try report(7), five = try report(5), six = try report(6)
        #expect(seven.top.map(\.name) == ["P7", "P6", "P5", "P4", "P3"])
        #expect(seven.rest == .init(label: "y 2 productos más", cost: 30))
        #expect(six.rest == .init(label: "y 1 producto más", cost: 10))
        #expect(five.rest == nil)
    }

    @Test("Nothing received: no rows and no division by zero")
    func empty() throws {
        let none = try purchases("""
        {"summary":{"totalReceivings":0,"totalQuantity":0,"totalCost":"0","averageCostPerUnit":"0.00"},"bySupplier":[],"byProduct":[]}
        """)
        #expect(none.isEmpty)
        #expect(none.suppliers.isEmpty)
    }

    @Test("Free goods cost nothing and draw no bar")
    func free() throws {
        let gift = try purchases("""
        {"summary":{"totalReceivings":1,"totalQuantity":5,"totalCost":"0","averageCostPerUnit":"0.00"},
         "bySupplier":[{"supplierId":"n","supplierName":"Nadro","receivingCount":1,"totalQuantity":5,"totalCost":"0"}],"byProduct":[]}
        """)
        #expect(!gift.isEmpty)
        #expect(gift.suppliers.map(\.share) == [0])
    }
}
