import Foundation
import Testing
@testable import FarmaciaKit

struct BusyHoursTests {
    // Square Reporting, last 90 days, Lolita. dayOfWeek 0 = Sunday.
    private let reference: [BusyHours.Cell] = [
        .init(dayOfWeek: 1, hour: 9, orders: 67), .init(dayOfWeek: 6, hour: 19, orders: 58),
        .init(dayOfWeek: 2, hour: 9, orders: 56), .init(dayOfWeek: 4, hour: 20, orders: 55),
        .init(dayOfWeek: 5, hour: 20, orders: 54), .init(dayOfWeek: 0, hour: 12, orders: 10),
    ]

    @Test("given the reference cells, should rank Mon 9h, Sat 19h, Tue 9h")
    func topThree() {
        let top = BusyHours(cells: reference).topSlots
        #expect(top.map(\.when) == ["Lunes, 9 a 10 h", "Sábado, 19 a 20 h", "Martes, 9 a 10 h"])
        #expect(top.map(\.orders) == [67, 58, 56])
    }

    @Test("given cells from 9 to 20 h, should lay out Monday-first rows over those hours")
    func grid() {
        let busy = BusyHours(cells: reference)
        #expect(busy.hours == Array(9...20))
        #expect(busy.days.map(\.label) == ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"])
    }

    @Test("given a tapped hour, should say its orders and its share of that day")
    func tapped() {
        let busy = BusyHours(cells: [.init(dayOfWeek: 1, hour: 9, orders: 67), .init(dayOfWeek: 1, hour: 10, orders: 133),
                                     .init(dayOfWeek: 6, hour: 11, orders: 1), .init(dayOfWeek: 6, hour: 12, orders: 300)])
        #expect(busy.slot(day: 1, hour: 9) == .init(when: "Lunes, 9 a 10 h", orders: 67))
        #expect(busy.share(day: 1, hour: 9) == "34% de los pedidos del lunes")
        #expect(busy.share(day: 6, hour: 11) == "Menos de 1% de los pedidos del sábado")
        #expect(busy.slot(day: 3, hour: 9) == .init(when: "Miércoles, 9 a 10 h", orders: 0))
        #expect(busy.share(day: 3, hour: 9) == nil && busy.share(day: 1, hour: 11) == nil)
    }

    @Test("given an hour the API left out, should count it as 0")
    func missingIsZero() {
        let busy = BusyHours(cells: reference)
        #expect(busy.orders(day: 3, hour: 15) == 0)
        #expect(busy.tone(day: 3, hour: 15) == 0)
    }

    @Test("given the busiest slot at 4 orders, should spread 0 to 4 over the five tones")
    func tones() {
        let busy = BusyHours(cells: (1...4).map { .init(dayOfWeek: $0, hour: 9, orders: $0) })
        #expect([0, 1, 2, 3, 4].map { busy.tone(day: $0, hour: 9) } == [0, 1, 2, 3, 4])
        #expect(BusyHours.toneCount == 5)
    }

    @Test("given a store with hundreds of orders, should keep the busiest in the top tone and the rest in proportion")
    func tonesInProportion() {
        let busy = BusyHours(cells: reference)
        #expect(busy.tone(day: 1, hour: 9) == 4)
        #expect(busy.tone(day: 0, hour: 12) == 0)
        #expect(busy.tone(day: 5, hour: 20) == 3)
    }

    @Test("given a slot late at night, should end it at midnight")
    func midnight() {
        #expect(BusyHours(cells: [.init(dayOfWeek: 3, hour: 23, orders: 1)]).topSlots.map(\.when) == ["Miércoles, 23 a 24 h"])
    }

    @Test("given an hour's row, should read its orders day by day")
    func spoken() {
        let busy = BusyHours(cells: [.init(dayOfWeek: 1, hour: 9, orders: 2), .init(dayOfWeek: 0, hour: 9, orders: 1)])
        #expect(busy.spoken(hour: 9) == "9 a 10 h: lunes 2, domingo 1")
    }

    @Test("given an hour without orders, should say so")
    func spokenEmpty() {
        let busy = BusyHours(cells: [.init(dayOfWeek: 1, hour: 9, orders: 2), .init(dayOfWeek: 1, hour: 11, orders: 1)])
        #expect(busy.spoken(hour: 10) == "10 a 11 h: sin pedidos")
    }

    @Test("given no cells, should be empty")
    func empty() {
        let busy = BusyHours(cells: [])
        #expect(busy.isEmpty && busy.hours.isEmpty && busy.topSlots.isEmpty)
    }

    @Test("given the API's JSON, should decode")
    func decodes() throws {
        let json = #"{"timezone":"America/Mexico_City","cells":[{"dayOfWeek":1,"hour":9,"orders":67}]}"#
        let response = try JSONDecoder().decode(BusyHours.Response.self, from: Data(json.utf8))
        #expect(response.timezone == "America/Mexico_City")
        #expect(BusyHours(cells: response.cells).orders(day: 1, hour: 9) == 67)
    }

    @Test("given Sat 19 h and Mon 9 h both at 50 orders, should list Monday 9 h first (equal counts: Monday-first, then earlier hour)")
    func tieOrder() {
        let busy = BusyHours(cells: [.init(dayOfWeek: 6, hour: 19, orders: 50), .init(dayOfWeek: 1, hour: 12, orders: 50),
                                     .init(dayOfWeek: 1, hour: 9, orders: 50), .init(dayOfWeek: 0, hour: 8, orders: 50)])
        #expect(busy.topSlots.map(\.when) == ["Lunes, 9 a 10 h", "Lunes, 12 a 13 h", "Sábado, 19 a 20 h"])
    }

    @Test("given the API's time zone, should name its city in the caption", arguments: [
        ("America/Mexico_City", "Hora de Ciudad de México"),
        ("America/Chicago", "Hora de Chicago"),
        ("America/Port_of_Spain", "Hora de Port of Spain"),
    ])
    func caption(timezone: String, expected: String) {
        #expect(BusyHours.caption(timezone: timezone) == expected)
    }
}
