import Foundation
import FarmaciaKit

// MARK: - Payroll ViewModel

/// Fills payroll notes in `ExpenseFormView` (editing an old expense):
/// - Team members pulled from Square
/// - Payroll summary (hours, worked days, cost) for a week or custom date range
/// The Nómina screen and shift edits are `NominaView` / `NominaViewModel` (S24).
///
/// Timezone note: the backend computes periods and durations against the
/// business timezone (America/Mexico_City) and returns durations as
/// minutes/hours — so nothing here depends on the device timezone. Dates are
/// only converted to local `Date` values for display/editing, using the
/// offset embedded in the RFC3339 timestamps.
@MainActor
class PayrollViewModel: ObservableObject {
    @Published var teamMembers: [TeamMember] = []
    @Published var selectedMember: TeamMember?
    @Published var summary: PayrollSummary?
    @Published var isLoadingMembers = false
    @Published var isLoadingSummary = false
    @Published var errorMessage: String?
    @Published var showError = false
    
    enum Granularity {
        case day, week, month, custom
    }

    /// Period selection mode: a day, week, or month (navigated via `periodOffset`), or a custom range.
    @Published var granularity: Granularity = .week
    /// Number of periods (in the active granularity's unit) before the current one. 0 = current.
    @Published var periodOffset = 0 {
        didSet { if granularity != .custom { Task { await loadSummary() } } }
    }
    @Published var customStart = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
    @Published var customEnd = Date()

    private let apiClient = APIClient.shared

    /// The day represented by `periodOffset` when granularity is `.day`.
    var selectedDay: Date {
        Calendar.current.date(byAdding: .day, value: -periodOffset, to: Date()) ?? Date()
    }

    /// The first day of the month represented by `periodOffset` when granularity is `.month`.
    var selectedMonthStart: Date {
        let calendar = Calendar.current
        let startOfThisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        return calendar.date(byAdding: .month, value: -periodOffset, to: startOfThisMonth) ?? startOfThisMonth
    }

    private var selectedMonthEnd: Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: DateComponents(month: 1, day: -1), to: selectedMonthStart) ?? selectedMonthStart
    }
    
    // MARK: - Team Members
    
    func loadTeamMembers() async {
        isLoadingMembers = true
        defer { isLoadingMembers = false }
        
        do {
            let response: TeamMembersResponse = try await apiClient.request(
                endpoint: .laborTeamMembers
            )
            teamMembers = response.data
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
        } catch {
            errorMessage = "Error al cargar el equipo"
            showError = true
        }
    }
    
    func selectMember(_ member: TeamMember) async {
        selectedMember = member
        await loadSummary()
    }
    
    // MARK: - Payroll Summary
    
    func loadSummary() async {
        guard let member = selectedMember else { return }
        
        isLoadingSummary = true
        defer { isLoadingSummary = false }
        
        var params: [String: String] = ["teamMemberId": member.id]
        switch granularity {
        case .week:
            params["weekOffset"] = String(periodOffset)
        case .day:
            let day = LocalDay.string(from: selectedDay)
            params["startDate"] = day
            params["endDate"] = day
        case .month:
            params["startDate"] = LocalDay.string(from: selectedMonthStart)
            params["endDate"] = LocalDay.string(from: selectedMonthEnd)
        case .custom:
            params["startDate"] = LocalDay.string(from: customStart)
            params["endDate"] = LocalDay.string(from: customEnd)
        }
        
        do {
            let response: PayrollSummaryResponse = try await apiClient.request(
                endpoint: .laborPayrollSummary,
                queryParams: params
            )
            summary = response.data
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
        } catch {
            errorMessage = "Error al cargar la nómina"
            showError = true
        }
    }
}
