import Foundation

// MARK: - Product List Load
//
// Page 1 loads from search, pull-to-refresh, first appear and tab switch; page 2+
// from infinite scroll. Each load takes a ticket and only applies its result if the
// ticket is still current, so a slow page 2 of the full catalog can't land inside
// newer search results, and an older page 1 can't replace a newer one.

/// The order of Ver todo. The server sorts the whole catalog before paging it; `name`
/// is this phone's own order for the rows it has (the server has no sort by name).
public enum ProductSortOption: String, CaseIterable, Sendable {
    case name = "Nombre"
    case stockAsc = "Existencias (Menor)"
    case stockDesc = "Existencias (Mayor)"
    case priceAsc = "Precio (Menor)"
    case priceDesc = "Precio (Mayor)"

    /// `sort` in GET /products; nil sends none.
    var apiValue: String? {
        switch self {
        case .name: nil
        case .stockAsc: "stockAsc"
        case .stockDesc: "stockDesc"
        case .priceAsc: "priceAsc"
        case .priceDesc: "priceDesc"
        }
    }

    /// Whether the rows really come in this order: the server repeats `sort` only when it applied it.
    public func isApplied(echoed: String?) -> Bool { apiValue == nil || apiValue == echoed }
}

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
    /// `.name` with a search, a chip or an Alertas list: those keep the server's order.
    public let sort: ProductSortOption

    public init(locationId: String, search: String?, filter: ProductFilter? = nil, facets: FacetSelection = FacetSelection(),
                sort: ProductSortOption = .name) {
        self.facets = facets
        self.locationId = locationId
        let trimmed = search?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.search = trimmed.isEmpty ? nil : trimmed
        self.filter = filter == .all ? nil : filter
        self.alert = nil
        self.sort = self.search == nil && self.filter == nil ? sort : .name
    }

    public init(locationId: String, alert: AlertList) {
        self.locationId = locationId
        search = nil
        filter = nil
        facets = FacetSelection()
        self.alert = alert
        sort = .name
    }

    /// The plain catalog: the only list that is cached, shown from cache first,
    /// and kept on screen (from cache) when a reload fails.
    public var isCatalog: Bool { isSortable && facets.isEmpty && sort == .name }

    /// The lists with the "Ordenar por" menu.
    public var isSortable: Bool { search == nil && filter == nil && alert == nil }

    /// Nombre is this phone's order, for Ver todo only. A category or supplier without a sort
    /// keeps the server's (newest first): sorting its first page would hide what's missing.
    public var sortsLoadedRowsByName: Bool { isCatalog }

    /// What the sort menu calls `option` in this list.
    public func title(for option: ProductSortOption) -> String {
        option == .name && !facets.isEmpty ? "Más nuevos" : option.rawValue
    }

    /// Repeatable params (`attr=Key:Value`) that a dictionary can't hold; the API client appends them.
    public var extraQueryItems: [URLQueryItem] { facets.queryItems.filter { $0.name == "attr" } }

    /// The GET /products query for one page of this list.
    public func params(page: Int, limit: Int) -> [String: String] {
        var params = ["locationId": locationId, "page": "\(page)", "limit": "\(limit)"]
        params["search"] = search
        params["filter"] = filter?.apiValue ?? alert?.apiFilter
        params["sort"] = sort.apiValue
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
    private var hasRemovedRow = false

    public init() {}

    /// A product left the list (archived, merged): the server's pages moved up by one, so the
    /// next page would skip a product. The list has to start over.
    public mutating func rowRemoved() { hasRemovedRow = true }

    /// Whether showing `query` needs page 1: its rows aren't on screen (never loaded,
    /// or its page 1 failed or was cancelled) and its page 1 isn't already loading,
    /// or the caller forces a refresh.
    public func needsFirstPage(_ query: ProductListQuery, force: Bool = false) -> Bool {
        if force { return true }
        let loadingIt = inFlight?.query == query && inFlight?.page == 1
        return shownQuery != query && !loadingIt
    }

    /// Coming back to a catalog scrolled past page 1: loading page 1 again would drop the
    /// other pages and the place. Chip lists do reload, so a product that no longer belongs leaves.
    public func keepsPlace(_ query: ProductListQuery) -> Bool {
        query.isSortable && shownQuery == query && currentPage > 1 && !hasRemovedRow
    }

    /// Starts over for `query`; any load still in flight becomes stale.
    public mutating func beginFirstPage(_ query: ProductListQuery) -> Ticket {
        generation += 1
        self.query = query
        currentPage = 0
        hasMore = false
        hasRemovedRow = false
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
