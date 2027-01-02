import Foundation
import Testing
@testable import FarmaciaKit

struct AppTourTests {
    private let mexico = TimeZone(identifier: "America/Mexico_City")!

    private func pages(_ day: String) throws -> [AppTour.Page] {
        AppTour.pages(now: try #require(LocalDay.date(from: day, timeZone: mexico)), timeZone: mexico)
    }

    @Test("The tour is four pages, each with its own title and something to look at")
    func fourPages() throws {
        let pages = try pages("2026-12-31")
        #expect(pages.count == 4)
        #expect(Set(pages.map(\.title)).count == pages.count)
        #expect(pages.allSatisfy { !$0.lead.isEmpty && !$0.rows.isEmpty })
    }

    @Test("The sample lots always expire in the next two months, whatever the day it's opened", arguments: [
        ("2026-12-31", "Vence en enero", "Vence en febrero"),
        ("2027-01-31", "Vence en febrero", "Vence en marzo"),
        ("2027-11-01", "Vence en diciembre", "Vence en enero"),
    ])
    func sampleExpiry(day: String, last: String, soon: String) throws {
        let rows = try pages(day).flatMap(\.rows)
        let lastChance = try #require(rows.first { $0.badge == "Última oportunidad" })
        let sellSoon = try #require(rows.first { $0.badge == "Vender pronto" })
        #expect(lastChance.detail.hasPrefix(last))
        #expect(sellSoon.detail.hasPrefix(soon))
    }
}
