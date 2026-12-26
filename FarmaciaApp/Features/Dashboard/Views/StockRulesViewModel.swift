import Foundation
import Observation
import FarmaciaKit

/// Ajustes' store rules and who receives from the suppliers.
@MainActor
@Observable
final class StockRulesViewModel {
    private struct Patch: Encodable {
        let locationId: String
        // Left out when nil: the server keeps them.
        let coverDays: Int?
        let noSalesMinDays: Int?
        let windowDays: Int?
        let lowMarginPct: Int?
    }

    var draft: StockRulesDraft?
    /// Every store's part; only the owner may read it.
    private(set) var receiving: [StoreReceiving] = []
    private(set) var hasFailed = false
    private(set) var isSaving = false
    private(set) var saveError: String?
    var toast: String?
    private var storeId: String?

    func load(storeId: String, isOwner: Bool) async {
        if self.storeId != storeId {
            self.storeId = storeId
            draft = nil
            receiving = []
            saveError = nil
            toast = nil
        }
        do {
            async let rules: ReportResponse<StockRules> = APIClient.shared.request(endpoint: .stockRules, queryParams: ["locationId": storeId])
            async let plan: ReportResponse<StoresReceiving>? = isOwner ? APIClient.shared.request(endpoint: .receivingPlan) : nil
            let (loaded, stores) = try await (rules.data, plan?.data.stores)
            guard self.storeId == storeId else { return }
            // A reload never throws away what the owner is changing.
            if draft?.hasChanges != true { draft = StockRulesDraft(loaded) }
            receiving = stores ?? []
            hasFailed = false
        } catch {
            guard self.storeId == storeId, !NetworkError.isCancellation(error) else { return }
            hasFailed = true
        }
    }

    func save(storeName: String) async {
        guard let storeId, let changes = draft?.changes, !changes.isEmpty, !isSaving else { return }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            let answer: ReportResponse<StockRules> = try await APIClient.shared.request(
                endpoint: .updateStockRules,
                body: Patch(locationId: storeId, coverDays: changes["coverDays"], noSalesMinDays: changes["noSalesMinDays"],
                            windowDays: changes["windowDays"], lowMarginPct: changes["lowMarginPct"]))
            guard self.storeId == storeId else { return }
            draft = StockRulesDraft(answer.data)
            toast = "Guardado para \(storeName)"
        } catch {
            guard self.storeId == storeId else { return }
            saveError = error.localizedDescription
        }
    }
}
