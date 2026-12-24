import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Por pedir")
struct PurchaseNeedsTests {
    private func decode(_ json: String) throws -> PurchaseNeeds {
        try JSONDecoder().decode(PurchaseNeedsResponse.self, from: Data(json.utf8)).data
    }

    private let buying = #"""
    {"success":true,"data":{"receivingLocationId":null,"suppliesLocationIds":["lol"],"rows":[
      {"product":{"id":"p1","name":"Metoprolol 100 mg"},"level":"out","priority":3,"needHere":4,"forOthers":[{"locationId":"lol","need":3,"fromSpare":1,"toOrder":2}],"toOrderTotal":6,"supplier":{"id":"nadro","name":"Nadro","cost":71}},
      {"product":{"id":"p2","name":"Gasa estéril"},"level":"low","priority":1,"needHere":2,"forOthers":[],"toOrderTotal":2,"supplier":{"id":"mx","name":"Mx","cost":8.4}},
      {"product":{"id":"p3","name":"Ácido fólico"},"level":"low","priority":0.5,"needHere":0,"forOthers":[],"toOrderTotal":0,"supplier":null}]}}
    """#

    private func names(_ id: String) -> String { id == "lol" ? "Lolita" : "Oriente" }

    private func entries(_ needs: PurchaseNeeds) -> [PurchaseEntry] {
        let stock = ["p1": 0, "p2": 9, "p3": 5], rate = ["p1": 0.5, "p2": 1.0, "p3": 2.0]
        return needs.rows.map { PurchaseEntry(row: $0, stock: stock[$0.productId], rate: rate[$0.productId], codes: ["750\($0.productId)", "7503003406051"]) }
    }

    @Test("given a store that orders, should ask for its own need plus the other store's")
    func ordering() throws {
        let row = try decode(buying).rows[0]
        #expect(row.headline(receivingStore: nil, stock: 0) == RowHeadline(pre: "pedir", big: "6", unit: "uds", tone: .caution))
        #expect(entries(try decode(buying))[0].context(storeName: names) == "Sin stock · 4 para aquí + 2 para Lolita · Nadro")
    }

    @Test("given only its own need, should not split it, and say how long the stock lasts")
    func ownNeed() throws {
        let entry = entries(try decode(buying))[1]
        #expect(entry.context(storeName: names) == "Alcanza 9 d · Mx")
    }

    @Test("given a need of 1, should say ud")
    func one() throws {
        let row = try decode(#"{"success":true,"data":{"receivingLocationId":null,"suppliesLocationIds":[],"rows":[{"product":{"id":"p","name":"X"},"level":"low","priority":1,"needHere":1,"forOthers":[],"toOrderTotal":1}]}}"#).rows[0]
        #expect(row.headline(receivingStore: nil, stock: 3)?.unit == "ud")
    }

    @Test("given only the other store needs it, should say it's for that store")
    func onlyOthers() throws {
        let needs = try decode(#"{"success":true,"data":{"receivingLocationId":null,"suppliesLocationIds":["lol"],"rows":[{"product":{"id":"p","name":"X"},"level":"out","priority":1,"needHere":0,"forOthers":[{"locationId":"lol","need":2,"fromSpare":0,"toOrder":2}],"toOrderTotal":2}]}}"#)
        let entry = PurchaseEntry(row: needs.rows[0], stock: 40, rate: 1, codes: [])
        #expect(entry.context(storeName: names) == "Alcanza 40 d · 2 para Lolita")
    }

    @Test("given stock on hand that can't be sold and an out alert, should say Sin stock")
    func expiredStock() throws {
        let entry = PurchaseEntry(row: try decode(buying).rows[0], stock: 5, rate: 1, codes: [], isOutHere: true)
        #expect(entry.context(storeName: names).hasPrefix("Sin stock"))
    }

    @Test("given a store that buys through another, should say what that store sends, then what it orders")
    func throughReceiving() throws {
        let needs = try decode(#"""
        {"success":true,"data":{"receivingLocationId":"ori","suppliesLocationIds":[],"rows":[
          {"product":{"id":"a","name":"A"},"level":"out","priority":2,"need":5,"receivingSends":3,"receivingOrders":2},
          {"product":{"id":"b","name":"B"},"level":"low","priority":1,"need":4,"receivingSends":0,"receivingOrders":4}]}}
        """#)
        #expect(needs.rows[0].headline(receivingStore: "Oriente", stock: 0) == RowHeadline(pre: "Oriente envía", big: "3", unit: "uds", tone: .neutral))
        #expect(needs.rows[1].headline(receivingStore: "Oriente", stock: 1) == RowHeadline(pre: "Oriente pide", big: "4", unit: "uds", tone: .neutral))
        #expect(needs.rows.allSatisfy { $0.isNeeded })
        let entry = PurchaseEntry(row: needs.rows[0], stock: 0, rate: 1, codes: [])
        #expect(entry.context(receivingStore: "Oriente", storeName: names) == "Sin stock · Oriente pide 2 más")
        #expect(PurchaseList.cost(of: [entry]) == nil)
    }

    @Test("given the chips, should split needed, out and low; one already on its way is not Por pedir")
    func chips() throws {
        let all = entries(try decode(buying))
        #expect(PurchaseChip.allCases.map { chip in all.filter { chip.includes($0.row) }.map(\.id) } == [["p1", "p2"], ["p1"], ["p2", "p3"]])
    }

    @Test("given a search, should match words without accents, or digits in a code")
    func search() throws {
        let all = entries(try decode(buying))
        func ids(_ q: String) -> [String] { PurchaseList.filter(all, search: q, supplierId: nil).map(\.id) }
        #expect(ids(" ") == ["p1", "p2", "p3"])
        #expect(ids("acido") == ["p3"])
        #expect(ids("esteril gasa") == ["p2"])
        #expect(ids("6051") == ["p1", "p2", "p3"])
        #expect(ids("100") == ["p1"])
        #expect(ids("nada") == [])
    }

    @Test("given a supplier, should keep only what it sells")
    func supplier() throws {
        #expect(PurchaseList.filter(entries(try decode(buying)), search: "", supplierId: "mx").map(\.id) == ["p2"])
    }

    @Test("given a sort, should keep the server's urgency or order by days left or sales")
    func sorts() throws {
        let all = entries(try decode(buying))
        #expect(PurchaseSort.urgent.sorted(all).map(\.id) == ["p1", "p2", "p3"])
        #expect(PurchaseSort.daysLeft.sorted(all).map(\.id) == ["p1", "p3", "p2"])
        #expect(PurchaseSort.bestSellers.sorted(all).map(\.id) == ["p3", "p2", "p1"])
    }

    @Test("given suppliers, should list the ones with something to order, by name, with how many")
    func suppliers() throws {
        let options = PurchaseList.suppliers(in: entries(try decode(buying)))
        #expect(options.map(\.name) == ["Mx", "Nadro"])
        #expect(options.map(\.products) == [1, 1])
    }

    @Test("given every cost, should total the order and the other stores' part")
    func cost() throws {
        let cost = PurchaseList.cost(of: entries(try decode(buying)))
        #expect(cost?.total == Decimal(string: "442.8"))
        #expect(cost?.others == ["lol": 142])
        #expect(cost?.missing == 0)
    }

    @Test("given a cost missing on something to order, should count it: the total is not the whole order")
    func costMissing() throws {
        let one = try decode(buying.replacingOccurrences(of: #"{"id":"mx","name":"Mx","cost":8.4}"#, with: "null"))
        #expect(PurchaseList.cost(of: entries(one))?.total == 426)
        #expect(PurchaseList.cost(of: entries(one))?.missing == 1)
    }

    @Test("given a supplier with no cost on record, should name it, and count it as missing, not free")
    func supplierWithoutCost() throws {
        let needs = try decode(buying.replacingOccurrences(of: #""cost":8.4"#, with: #""cost":null"#))
        #expect(entries(needs)[1].context(storeName: names) == "Alcanza 9 d · Mx")
        #expect(PurchaseList.cost(of: entries(needs))?.total == 426)
        #expect(PurchaseList.cost(of: entries(needs))?.missing == 1)
    }

    @Test("given a server that sends no supplier, should show no total and no suppliers")
    func oldServer() throws {
        let old = try decode(#"{"success":true,"data":{"receivingLocationId":null,"suppliesLocationIds":[],"rows":[{"product":{"id":"p","name":"X"},"level":"low","priority":1,"needHere":1,"forOthers":[],"toOrderTotal":1}]}}"#)
        #expect(PurchaseList.cost(of: entries(old)) == nil)
        #expect(PurchaseList.suppliers(in: entries(old)).isEmpty)
        #expect(PurchaseList.cost(of: []) == nil)
    }
}
