import Foundation

// MARK: - Product List Load
//
// Page 1 loads from search, pull-to-refresh, first appear and tab switch; page 2+
// from infinite scroll. Each load takes a ticket and only applies its result if the
// ticket is still current, so a slow page 2 of the full catalog can't land inside
// newer search results, and an older page 1 can't replace a newer one.

public struct ProductListQuery: Hashable, Sendable {
    public let locationId: String
    /// Trimmed; empty means no search (the full catalog).
    public let search: String?
    /// The chip the server filters by (GET /products?filter=); nil for Todos.
    public let filter: ProductFilter?
    /// An Alertas list (ranked by the server); nil for Productos.
    public let alert: AlertList?

    /// Categoría, subcategoría, proveedor and attributes picked in Filtros.
    public let facets: FacetSelection

    public init(locationId: String, search: String?, filter: ProductFilter? = nil, facets: FacetSelection = FacetSelection()) {
        self.facets = facets
        self.locationId = locationId
        let trimmed = search?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.search = trimmed.isEmpty ? nil : trimmed
        self.filter = filter == .all ? nil : filter
        self.alert = nil
    }

    public init(locationId: String, alert: AlertList) {
        self.locationId = locationId
        search = nil
        filter = nil
        facets = FacetSelection()
        self.alert = alert
    }

    /// The plain catalog: the only list that is cached, shown from cache first,
    /// and kept on screen (from cache) when a reload fails.
    public var isCatalog: Bool { search == nil && filter == nil && alert == nil && facets.isEmpty }

    /// Repeatable params (`attr=Key:Value`) that a dictionary can't hold; the API client appends them.
    public var extraQueryItems: [URLQueryItem] { facets.queryItems.filter { $0.name == "attr" } }

    /// The GET /products query for one page of this list.
    public func params(page: Int, limit: Int) -> [String: String] {
        var params = ["locationId": locationId, "page": "\(page)", "limit": "\(limit)"]
        params["search"] = search
        params["filter"] = filter?.apiValue ?? alert?.apiFilter
        for item in facets.queryItems where item.name != "attr" { params[item.name] = item.value }
        return params
    }
}

public struct ProductListLoad: Sendable {
    public struct Ticket: Equatable, Sendable {
        fileprivate let generation: Int
        public let query: ProductListQuery
        public let page: Int
    }

    public private(set) var query: ProductListQuery?
    public private(set) var currentPage = 0
    public private(set) var hasMore = false
    /// The query the rows on screen belong to (nil: none, or cleared). A reload of
    /// this same list keeps them; any other list starts empty.
    public private(set) var shownQuery: ProductListQuery?
    private var generation = 0
    private var inFlight: Ticket?

    public init() {}

    /// Whether showing `query` needs page 1: its rows aren't on screen (never loaded,
    /// or its page 1 failed or was cancelled) and its page 1 isn't already loading,
    /// or the caller forces a refresh.
    public func needsFirstPage(_ query: ProductListQuery, force: Bool = false) -> Bool {
        if force { return true }
        let loadingIt = inFlight?.query == query && inFlight?.page == 1
        return shownQuery != query && !loadingIt
    }

    /// Starts over for `query`; any load still in flight becomes stale.
    public mutating func beginFirstPage(_ query: ProductListQuery) -> Ticket {
        generation += 1
        self.query = query
        currentPage = 0
        hasMore = false
        let ticket = Ticket(generation: generation, query: query, page: 1)
        inFlight = ticket
        return ticket
    }

    /// The next page for the current query, or nil while another load is in flight
    /// or there are no more pages.
    public mutating func beginNextPage() -> Ticket? {
        guard let query, inFlight == nil, hasMore else { return nil }
        let ticket = Ticket(generation: generation, query: query, page: currentPage + 1)
        inFlight = ticket
        return ticket
    }

    /// True if the result for `ticket` should be applied; records the page as loaded.
    public mutating func accept(_ ticket: Ticket, hasMore: Bool) -> Bool {
        guard ticket == inFlight else { return false }
        inFlight = nil
        currentPage = ticket.page
        self.hasMore = hasMore
        if ticket.page == 1 { shownQuery = ticket.query }
        return true
    }

    /// The caller put other rows on screen: cached ones for `query`, or none (nil).
    public mutating func showRows(of query: ProductListQuery?) {
        shownQuery = query
    }

    /// The load for `ticket` failed or was cancelled; the same page can be retried.
    /// Returns false for a stale ticket, whose failure the caller should ignore.
    @discardableResult
    public mutating func fail(_ ticket: Ticket) -> Bool {
        guard ticket == inFlight else { return false }
        inFlight = nil
        return true
    }
}
