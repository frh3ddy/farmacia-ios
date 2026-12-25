import Foundation
import FarmaciaKit

// MARK: - Reports ViewModel

@MainActor
class ReportsViewModel: ObservableObject {
    @Published var valuationReport: ValuationReport?
    @Published var receivingSummaryReport: ReceivingSummaryReport?

    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var showError = false

    private let apiClient = APIClient.shared

    // Date range
    @Published var startDate: Date
    @Published var endDate: Date

    /// Inicio passes its own period, so the report shows the same figures.
    init(period: DashboardPeriod = .thisMonth) {
        (startDate, endDate) = period.dates()
    }

    // MARK: - Valuation Report

    func loadValuationReport(locationId: String?) async {
        isLoading = true
        defer { isLoading = false }

        var params: [String: String] = [:]
        if let locationId = locationId {
            params["locationId"] = locationId
        }

        do {
            let response: ReportResponse<ValuationReport> = try await apiClient.request(
                endpoint: .valuationReport,
                queryParams: params.isEmpty ? nil : params
            )
            valuationReport = response.data
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
        } catch {
            errorMessage = "Error al cargar reporte de valuación"
            showError = true
        }
    }

    // MARK: - Receiving Summary Report

    func loadReceivingSummaryReport(locationId: String?) async {
        isLoading = true
        defer { isLoading = false }

        var params: [String: String] = [
            "startDate": LocalDay.string(from: startDate),
            "endDate": LocalDay.string(from: endDate)
        ]
        if let locationId = locationId {
            params["locationId"] = locationId
        }

        do {
            let response: ReportResponse<ReceivingSummaryReport> = try await apiClient.request(
                endpoint: .receivingSummaryReport,
                queryParams: params
            )
            receivingSummaryReport = response.data
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
        } catch {
            errorMessage = "Error al cargar resumen de recepciones"
            showError = true
        }
    }

}

// MARK: - Report Response

struct ReportResponse<T: Decodable>: Decodable {
    let success: Bool
    let data: T
}
