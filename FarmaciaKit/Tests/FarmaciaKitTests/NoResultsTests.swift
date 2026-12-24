import Testing
@testable import FarmaciaKit

@Suite struct NoResultsTests {
    @Test("given a search, should name what was typed, trimmed")
    func search() {
        #expect(NoResults.title(search: " suero ") == "Sin resultados para «suero»")
    }

    @Test("given only filters (or blank text), should say nothing matches the filters")
    func filtersOnly() {
        #expect(NoResults.title(search: "") == "Nada con estos filtros")
        #expect(NoResults.title(search: "  ") == "Nada con estos filtros")
    }
}
