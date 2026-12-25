import Foundation
import FarmaciaKit

/// The reports behind one line of Resultados.
@MainActor
final class ResultDetailViewModel: ObservableObject {
    @Published private var goods: SoldGoods?
    @Published private var days: MarginDays?
    @Published private var impact: MermaImpact?
    @Published private var expenses: ExpenseShares?
    @Published private var months: ExpenseShares?
    @Published private(set) var refresh = RefreshState()
    /// The store the figures are of.
    private(set) var storeId: String?

    func detail(_ kind: StoreResult.Detail, result: StoreResult, lowestFirst: Bool) -> ResultDetail? {
        switch kind {
        case .salesAndCost: goods.map { .salesAndCost($0, result: result) }
        case .gross: goods.map { .gross($0, days: days, result: result, lowestFirst: lowestFirst) }
        case .merma: impact.map { .merma($0, result: result) }
        case .expenses: expenses.map { .expenses($0, months: months, result: result) }
        }
    }

    func load(_ kind: StoreResult.Detail, range: ResultsRange, storeId: String) async {
        if self.storeId != storeId {
            self.storeId = storeId
            (goods, days, impact, expenses, months) = (nil, nil, nil, nil, nil)
            refresh = RefreshState()
        }
        let (start, end) = range.days()
        let query = ["locationId": storeId, "startDate": start, "endDate": end]
        let results: [Bool?]
        switch kind {
        case .salesAndCost:
            results = [await fetch(SoldGoods.self, .cogsReport, query.merging(["groupByCategory": "true"]) { $1 }) { self.goods = $0 }]
        case .gross:
            async let goods = fetch(SoldGoods.self, .cogsReport, query) { self.goods = $0 }
            async let days = fetch(MarginDays.self, .profitMarginReport, query) { self.days = $0 }
            results = await [goods, days]
        case .merma:
            results = [await fetch(MermaImpact.self, .adjustmentImpactReport, query) { self.impact = $0 }]
        case .expenses:
            async let shares = fetch(ExpenseShares.self, .expenseSummary, query) { self.expenses = $0 }
            async let months = fetch(ExpenseShares.self, .expenseSummary,
                                     query.merging(["startDate": ResultDetail.monthsStart(end: end), "includeMonthly": "true"]) { $1 }) { self.months = $0 }
            results = await [shares, months]
        }
        if self.storeId == storeId { refresh.finish(results) }
    }

    /// Whether it loaded; nil: cancelled. An answer for the store just left is dropped.
    private func fetch<Answer: Decodable>(_: Answer.Type, _ endpoint: APIEndpoint, _ query: [String: String],
                                          apply: @MainActor (Answer) -> Void) async -> Bool? {
        do {
            let answer: ReportResponse<Answer> = try await APIClient.shared.request(endpoint: endpoint, queryParams: query)
            if query["locationId"] == storeId { apply(answer.data) }
            return true
        } catch {
            return NetworkError.isCancellation(error) ? nil : false
        }
    }
}
