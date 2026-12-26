import Foundation
import FarmaciaKit

/// Recepciones: one report per store and, for the owner, one for the whole business. One failing
/// doesn't hide the others.
@MainActor
final class PurchasesViewModel: ObservableObject {
    /// The key of every store together.
    static let business = ""

    @Published private(set) var purchases: [String: Purchases] = [:]
    @Published private(set) var refresh = RefreshState()
    /// The dates the figures cover.
    @Published private(set) var range: ResultsRange?
    private var key: String?

    /// `scopes`: store ids, and `business`.
    func load(range: ResultsRange, scopes: [String]) async {
        let (start, end) = range.days()
        let key = "\(start)|\(end)|\(scopes.joined(separator: ","))"
        if self.key != key {
            self.key = key
            self.range = range
            purchases = [:]
            refresh = RefreshState()
        }
        let results = await withTaskGroup(of: Bool?.self) { group in
            for scope in scopes {
                group.addTask { await self.fetch(scope, ["startDate": start, "endDate": end], key) }
            }
            return await group.reduce(into: [Bool?]()) { $0.append($1) }
        }
        if key == self.key { refresh.finish(results) }
    }

    /// Whether it loaded; nil: cancelled. An answer for dates just left is dropped.
    private func fetch(_ scope: String, _ dates: [String: String], _ key: String) async -> Bool? {
        var query = dates
        if scope != Self.business { query["locationId"] = scope }
        do {
            let answer: ReportResponse<ReceivingSummaryReport> = try await APIClient.shared.request(
                endpoint: .receivingSummaryReport, queryParams: query)
            if key == self.key { purchases[scope] = Purchases(answer.data) }
            return true
        } catch {
            return NetworkError.isCancellation(error) ? nil : false
        }
    }
}
