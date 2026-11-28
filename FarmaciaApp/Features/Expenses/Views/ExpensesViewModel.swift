import SwiftUI
import FarmaciaKit

// MARK: - Expenses ViewModel

@MainActor
class ExpensesViewModel: ObservableObject {
    @Published var expenses: [Expense] = []
    @Published var summary: ExpenseSummary?
    @Published var isLoading = false
    @Published var isSubmitting = false
    @Published var errorMessage: String?
    @Published var showError = false
    @Published var successMessage: String?
    @Published var showSuccess = false
    
    private let apiClient = APIClient.shared
    
    // MARK: - Load Expenses
    
    func loadExpenses(locationId: String) async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            let response: ExpenseListResponse = try await apiClient.request(
                endpoint: .listExpenses,
                queryParams: ["locationId": locationId]
            )
            expenses = response.data.sorted { $0.date > $1.date }
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
        } catch {
            errorMessage = "Error al cargar gastos"
            showError = true
        }
    }
    
    // MARK: - Load Summary
    
    func loadSummary(locationId: String) async {
        do {
            let response: ExpenseSummaryResponse = try await apiClient.request(
                endpoint: .expenseSummary,
                queryParams: ["locationId": locationId]
            )
            summary = response.data
        } catch {
            // Summary is optional, don't show error
            print("Failed to load expense summary: \(error)")
        }
    }
    
    // MARK: - Create Expense
    
    func createExpense(
        locationId: String,
        type: ExpenseType,
        amount: Double,
        date: Date,
        description: String?,
        vendor: String?,
        reference: String?,
        isPaid: Bool,
        paidAt: Date?,
        notes: String?
    ) async -> Bool {
        isSubmitting = true
        defer { isSubmitting = false }
        
        // Format date as YYYY-MM-DD string to avoid timezone issues
        let dateString = LocalDay.string(from: date)
        
        let request = CreateExpenseRequest(
            locationId: locationId,
            type: type.rawValue,
            amount: amount,
            date: dateString,
            description: description,
            vendor: vendor,
            reference: reference,
            isPaid: isPaid,
            paidAt: isPaid ? (paidAt ?? date) : nil,
            notes: notes,
            createdBy: nil,
            clientRequestId: UUID().uuidString
        )

        do {
            let response: ExpenseCreateResponse = try await apiClient.request(
                endpoint: .createExpense,
                body: request
            )
            successMessage = response.message
            showSuccess = true
            await loadExpenses(locationId: locationId)
            await loadSummary(locationId: locationId)
            return true
        } catch NetworkError.queuedForSync {
            return true
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
            return false
        } catch {
            errorMessage = "Error al crear gasto"
            showError = true
            return false
        }
    }
    
    // MARK: - Update Expense
    
    func updateExpense(
        id: String,
        locationId: String,
        type: ExpenseType?,
        amount: Double?,
        date: Date?,
        description: String?,
        vendor: String?,
        reference: String?,
        isPaid: Bool?,
        paidAt: Date?,
        notes: String?
    ) async -> Bool {
        isSubmitting = true
        defer { isSubmitting = false }
        
        // Format date as YYYY-MM-DD string if provided
        let dateString = date.map { LocalDay.string(from: $0) }
        
        let request = UpdateExpenseRequest(
            type: type?.rawValue,
            amount: amount,
            date: dateString,
            description: description,
            vendor: vendor,
            reference: reference,
            isPaid: isPaid,
            paidAt: paidAt,
            notes: notes
        )
        
        do {
            let _: ExpenseCreateResponse = try await apiClient.request(
                endpoint: .updateExpense(id: id),
                body: request
            )
            successMessage = "Gasto actualizado"
            showSuccess = true
            await loadExpenses(locationId: locationId)
            await loadSummary(locationId: locationId)
            return true
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
            return false
        } catch {
            errorMessage = "Error al actualizar gasto"
            showError = true
            return false
        }
    }
    
    // MARK: - Delete Expense
    
    func deleteExpense(id: String, locationId: String) async -> Bool {
        do {
            let _: ExpenseActionResponse = try await apiClient.request(
                endpoint: .deleteExpense(id: id)
            )
            successMessage = "Gasto eliminado"
            showSuccess = true
            await loadExpenses(locationId: locationId)
            await loadSummary(locationId: locationId)
            return true
        } catch let error as NetworkError {
            errorMessage = error.errorDescription
            showError = true
            return false
        } catch {
            errorMessage = "Error al eliminar gasto"
            showError = true
            return false
        }
    }
    
    // MARK: - Mark as Paid
    
    func markAsPaid(id: String, locationId: String) async -> Bool {
        return await updateExpense(
            id: id,
            locationId: locationId,
            type: nil,
            amount: nil,
            date: nil,
            description: nil,
            vendor: nil,
            reference: nil,
            isPaid: true,
            paidAt: Date(),
            notes: nil
        )
    }
}

// MARK: - Expense Action Response

struct ExpenseActionResponse: Decodable {
    let success: Bool
    let message: String
}
