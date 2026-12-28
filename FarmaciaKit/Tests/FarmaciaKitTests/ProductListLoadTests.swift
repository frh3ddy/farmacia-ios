import Testing
@testable import FarmaciaKit

/// The product list loads page 1 from several triggers (search, refresh, tab switch)
/// and page 2+ from infinite scroll. Only results for the current query and page may land.
/// (Mutating calls sit outside `#expect`, which can't take them.)
struct ProductListLoadTests {
    let catalog = ProductListQuery(locationId: "centro", search: nil)
    let ibup = ProductListQuery(locationId: "centro", search: "ibup")

    /// A state with page 1 of `query` loaded and more pages available.
    func loaded(_ query: ProductListQuery) -> ProductListLoad {
        var state = ProductListLoad()
        _ = state.accept(state.beginFirstPage(query), hasMore: true)
        return state
    }

    @Test("given searches \"  ibup \" and \"ibup\" at the same location, should be the same query")
    func normalizesSearch() {
        #expect(ProductListQuery(locationId: "centro", search: "  ibup ") == ibup)
        #expect(ProductListQuery(locationId: "centro", search: "   ") == catalog)
        #expect(ProductListQuery(locationId: "norte", search: "ibup") != ibup)
    }

    @Test("given the same search with a different filter, should be a different query; given Todos, the same as no filter")
    func filterIsPartOfTheQuery() {
        let expiring = ProductListQuery(locationId: "centro", search: "ibup", filter: .expiringSoon)
        #expect(expiring != ibup)
        #expect(expiring.filter == .expiringSoon)
        #expect(ProductListQuery(locationId: "centro", search: "ibup", filter: .all) == ibup)
    }

    @Test("given each filter, should send its API value; given Todos, none",
          arguments: [(ProductFilter.all, nil), (.lowStock, "lowStock"), (.outOfStock, "outOfStock"), (.inStock, "inStock"),
                      (.atRisk, "atRisk"), (.expiringSoon, "expiring"), (.lowMargin, "lowMargin")] as [(ProductFilter, String?)])
    func apiValue(filter: ProductFilter, expected: String?) {
        #expect(filter.apiValue == expected)
    }

    @Test("given a search for \"ibup\", should send the store, page, limit and search term")
    func searchParams() {
        #expect(ibup.params(page: 1, limit: 50) == ["locationId": "centro", "page": "1", "limit": "50", "search": "ibup"])
    }

    @Test("given the low-stock chip on page 2, should send filter=lowStock and no search")
    func filterParams() {
        let lowStock = ProductListQuery(locationId: "centro", search: nil, filter: .lowStock)
        #expect(lowStock.params(page: 2, limit: 50) == ["locationId": "centro", "page": "2", "limit": "50", "filter": "lowStock"])
    }

    @Test("given a search or a filter, isCatalog should be false; given neither, true")
    func isCatalog() {
        #expect(catalog.isCatalog)
        #expect(!ibup.isCatalog)
        #expect(!ProductListQuery(locationId: "centro", search: nil, filter: .lowStock).isCatalog)
    }

    @Test("given a page-2 load started for the full catalog, when a search begins before it returns, should reject the page-2 result")
    func stalePageTwo() throws {
        var state = loaded(catalog)
        let pageTwo = try #require(state.beginNextPage() as ProductListLoad.Ticket?)
        let search = state.beginFirstPage(ibup)
        let searchAccepted = state.accept(search, hasMore: false)
        let pageTwoAccepted = state.accept(pageTwo, hasMore: true)

        #expect(searchAccepted)
        #expect(!pageTwoAccepted)
        #expect(state.currentPage == 1)
        #expect(!state.hasMore)
    }

    @Test("given a refresh of the same catalog while its page 2 is in flight, should reject the old page 2")
    func refreshDuringPageTwo() throws {
        var state = loaded(catalog)
        let oldPageTwo = try #require(state.beginNextPage() as ProductListLoad.Ticket?)
        let refresh = state.beginFirstPage(catalog)
        let oldPageTwoAccepted = state.accept(oldPageTwo, hasMore: true)
        let refreshAccepted = state.accept(refresh, hasMore: true)

        #expect(!oldPageTwoAccepted)
        #expect(refreshAccepted)
        #expect(state.currentPage == 1)
    }

    @Test("given two first-page loads, should accept only the latest")
    func latestFirstPageWins() {
        var state = ProductListLoad()
        let older = state.beginFirstPage(catalog)
        let newer = state.beginFirstPage(ibup)
        let olderAccepted = state.accept(older, hasMore: true)
        let newerAccepted = state.accept(newer, hasMore: true)

        #expect(!olderAccepted)
        #expect(newerAccepted)
        #expect(state.query == ibup)
    }

    @Test("given page 2 for the current query, should accept it and move to the next page")
    func pageTwoAdvances() throws {
        var state = loaded(catalog)
        let pageTwo = try #require(state.beginNextPage() as ProductListLoad.Ticket?)
        let accepted = state.accept(pageTwo, hasMore: true)
        let pageThree = state.beginNextPage()

        #expect(pageTwo.page == 2)
        #expect(pageTwo.query == catalog)
        #expect(accepted)
        #expect(state.currentPage == 2)
        #expect(pageThree?.page == 3)
    }

    @Test("given a load-more before anything loaded, during page 1, during another load-more, or after the last page, should not start one")
    func noLoadMore() throws {
        var state = ProductListLoad()
        let beforeLoad = state.beginNextPage()
        let first = state.beginFirstPage(catalog)
        let duringFirst = state.beginNextPage()
        _ = state.accept(first, hasMore: true)
        let pageTwo = try #require(state.beginNextPage() as ProductListLoad.Ticket?)
        let duringPageTwo = state.beginNextPage()
        _ = state.accept(pageTwo, hasMore: false)
        let afterLast = state.beginNextPage()

        #expect(beforeLoad == nil)
        #expect(duringFirst == nil)
        #expect(duringPageTwo == nil)
        #expect(afterLast == nil)
    }

    @Test("given a failed load-more, should allow retrying the same page")
    func retryAfterFailure() throws {
        var state = loaded(catalog)
        let wasCurrent = state.fail(try #require(state.beginNextPage() as ProductListLoad.Ticket?))
        let retry = state.beginNextPage()
        #expect(wasCurrent)
        #expect(retry?.page == 2)
    }

    @Test("given a stale ticket fails, should not unblock the current load")
    func staleFailureIgnored() {
        var state = ProductListLoad()
        let older = state.beginFirstPage(catalog)
        _ = state.beginFirstPage(ibup)
        let wasCurrent = state.fail(older)
        let loadMore = state.beginNextPage()
        #expect(!wasCurrent) // so the caller leaves the newer load's spinner alone
        #expect(loadMore == nil) // the search's page 1 is still in flight
    }

    // Which query the rows on screen belong to: a reload of that same list keeps
    // them (no flash to empty, scroll kept); any other list starts empty.

    @Test("given page 1 of a query accepted, should report that query's rows as shown")
    func shownAfterAccept() {
        let state = loaded(ibup)
        #expect(state.shownQuery == ibup)
    }

    @Test("given a reload of the shown query in flight, should still report its rows as shown")
    func shownDuringReload() {
        var state = loaded(ibup)
        _ = state.beginFirstPage(ibup)
        #expect(state.shownQuery == ibup)
    }

    @Test("given a stale page 1 for another query, should not mark it shown")
    func staleNotShown() {
        var state = loaded(catalog)
        let old = state.beginFirstPage(ibup)
        _ = state.beginFirstPage(catalog)
        _ = state.accept(old, hasMore: false)
        #expect(state.shownQuery == catalog)
    }

    @Test("given cached rows shown, then rows cleared, should report each")
    func showRows() {
        var state = ProductListLoad()
        state.showRows(of: catalog)
        let afterCache = state.shownQuery
        state.showRows(of: nil)
        #expect(afterCache == catalog)
        #expect(state.shownQuery == nil)
    }

    // MARK: Sort (GET /products?sort=)

    @Test("given a sort, should ask the server for it; given Nombre, should send none", arguments: [
        (ProductSortOption.name, nil), (.stockAsc, "stockAsc"), (.stockDesc, "stockDesc"),
        (.priceAsc, "priceAsc"), (.priceDesc, "priceDesc"),
    ] as [(ProductSortOption, String?)])
    func sortParam(sort: ProductSortOption, expected: String?) {
        let query = ProductListQuery(locationId: "centro", search: nil, sort: sort)
        #expect(query.params(page: 2, limit: 50)["sort"] == expected)
    }

    @Test("given a search or a chip, should drop the sort: the server ignores it there")
    func sortDropped() {
        #expect(ProductListQuery(locationId: "centro", search: "ibup", sort: .priceAsc) == ibup)
        let chip = ProductListQuery(locationId: "centro", search: nil, filter: .outOfStock, sort: .priceAsc)
        #expect(chip.sort == .name)
        #expect(!chip.isSortable)
    }

    @Test("given a category, should keep the sort")
    func sortWithFacets() {
        let query = ProductListQuery(locationId: "centro", search: nil, facets: FacetSelection(categoryId: "c1"), sort: .priceAsc)
        #expect(query.params(page: 1, limit: 50)["sort"] == "priceAsc")
        #expect(query.isSortable)
    }

    @Test("given a sorted catalog, should not be the cached list, which has another order")
    func sortedIsNotTheCache() {
        #expect(catalog.isCatalog)
        #expect(!ProductListQuery(locationId: "centro", search: nil, sort: .priceAsc).isCatalog)
    }

    @Test("given a new sort with page 2 in flight, should start at page 1 and drop that page")
    func sortChangeRestarts() throws {
        var state = loaded(catalog)
        let next = state.beginNextPage()
        let page2 = try #require(next)
        let cheapest = ProductListQuery(locationId: "centro", search: nil, sort: .priceAsc)
        #expect(state.needsFirstPage(cheapest))
        let page1 = state.beginFirstPage(cheapest)
        let late = state.accept(page2, hasMore: true)
        let landed = state.accept(page1, hasMore: true)
        #expect(!late)
        #expect(landed)
        let following = state.beginNextPage()
        #expect(following?.query.sort == .priceAsc)
    }

    @Test("given the server's answer, should name the order only when it was applied", arguments: [
        (ProductSortOption.priceAsc, "priceAsc", true), (.priceAsc, nil, false), (.priceAsc, "stockAsc", false), (.name, nil, true),
    ] as [(ProductSortOption, String?, Bool)])
    func sortApplied(sort: ProductSortOption, echoed: String?, expected: Bool) {
        #expect(sort.isApplied(echoed: echoed) == expected)
    }

    @Test("given the catalog scrolled past page 1, coming back should keep its rows; given one page, a chip list or another order, should reload")
    func keepsPlace() throws {
        func scrolled(_ query: ProductListQuery) throws -> ProductListLoad {
            var state = loaded(query)
            let next = state.beginNextPage()
            _ = state.accept(try #require(next), hasMore: true)
            return state
        }
        let cheapest = ProductListQuery(locationId: "centro", search: nil, sort: .priceAsc)
        let outOfStock = ProductListQuery(locationId: "centro", search: nil, filter: .outOfStock)
        #expect(try scrolled(cheapest).keepsPlace(cheapest))
        #expect(try scrolled(catalog).keepsPlace(catalog))
        #expect(!loaded(cheapest).keepsPlace(cheapest))
        #expect(try !scrolled(cheapest).keepsPlace(catalog))
        #expect(try !scrolled(outOfStock).keepsPlace(outOfStock))
    }

    @Test("given a product archived or merged, coming back should reload once: the next page would skip one")
    func removedRowReloads() throws {
        var state = loaded(catalog)
        let next = state.beginNextPage()
        _ = state.accept(try #require(next), hasMore: true)
        state.rowRemoved()
        let afterRemoval = state.keepsPlace(catalog)
        _ = state.accept(state.beginFirstPage(catalog), hasMore: true)
        let again = state.beginNextPage()
        _ = state.accept(try #require(again), hasMore: true)
        #expect(!afterRemoval)
        #expect(state.keepsPlace(catalog))
    }

    @Test("given a category with no sort, should keep the server's order and not call it Nombre")
    func unsortedCategory() {
        let category = ProductListQuery(locationId: "centro", search: nil, facets: FacetSelection(categoryId: "c1"))
        #expect(!category.sortsLoadedRowsByName)
        #expect(category.title(for: .name) == "Más nuevos")
        #expect(category.title(for: .priceAsc) == "Precio (Menor)")
        #expect(catalog.sortsLoadedRowsByName)
        #expect(catalog.title(for: .name) == "Nombre")
        #expect(!ProductListQuery(locationId: "centro", search: nil, sort: .priceAsc).sortsLoadedRowsByName)
    }
}
