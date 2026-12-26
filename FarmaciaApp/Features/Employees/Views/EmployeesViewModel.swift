import Foundation
import FarmaciaKit

@MainActor
@Observable
final class EmployeesViewModel {
    private(set) var employees: [Employee] = []
    private(set) var hasLoaded = false
    private(set) var failure: String?

    func load() async {
        do {
            let response: EmployeeListResponse = try await APIClient.shared.request(endpoint: .listEmployees)
            employees = response.data
            hasLoaded = true
            failure = nil
        } catch {
            guard !Task.isCancelled else { return }
            failure = Self.text(error)
        }
    }

    /// Nil when it couldn't be read.
    func hasPassword(id: String) async -> Bool? {
        let response: EmployeeDetailResponse? = try? await APIClient.shared.request(endpoint: .getEmployee(id: id))
        return response?.data.hasPassword
    }

    // Each returns what went wrong, for the sheet or screen that asked; nil when it worked.

    func create(_ request: CreateEmployeeRequest) async -> String? {
        await change { let _: CreateEmployeeResponse = try await APIClient.shared.request(endpoint: .createEmployee, body: request) }
    }

    func setPIN(employeeId: String, pin: String) async -> String? {
        await change {
            let _: EmployeeActionResponse = try await APIClient.shared.request(endpoint: .resetPIN(employeeId: employeeId), body: SetPINRequest(pin: pin))
        }
    }

    func deactivate(id: String) async -> String? {
        await change { let _: EmployeeActionResponse = try await APIClient.shared.request(endpoint: .deleteEmployee(id: id)) }
    }

    /// The email goes first: without it the password can't be used, and trying again only sends what's missing.
    func setPassword(id: String, form: PasswordForm) async -> String? {
        await change {
            if let email = form.email {
                let _: EmployeeActionResponse = try await APIClient.shared.request(
                    endpoint: .updateEmployee(id: id), body: UpdateEmployeeRequest(name: nil, email: email, isActive: nil))
            }
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .setPassword(employeeId: id), body: SetPasswordRequest(password: form.new))
        }
    }

    /// Deactivating took every store away, so coming back needs one. The store goes first: if the rest fails, nobody is active without one.
    func reactivate(id: String, storeId: String) async -> String? {
        await change {
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .assignLocations(employeeId: id), body: AssignLocationRequest(locationId: storeId, role: .cashier))
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .updateEmployee(id: id), body: UpdateEmployeeRequest(name: nil, email: nil, isActive: true))
        }
    }

    func changeRole(id: String, storeId: String, to role: StaffRole) async -> String? {
        await change {
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .updateEmployeeLocation(employeeId: id, locationId: storeId), body: ChangeRoleRequest(role: role))
        }
    }

    func addStore(id: String, storeId: String, role: StaffRole) async -> String? {
        await change {
            let _: EmployeeActionResponse = try await APIClient.shared.request(
                endpoint: .assignLocations(employeeId: id), body: AssignLocationRequest(locationId: storeId, role: role))
        }
    }

    func removeStore(id: String, storeId: String) async -> String? {
        await change {
            let _: EmployeeActionResponse = try await APIClient.shared.request(endpoint: .removeEmployeeLocation(employeeId: id, locationId: storeId))
        }
    }

    private func change(_ send: () async throws -> Void) async -> String? {
        do {
            try await send()
        } catch {
            // Part of it may be saved (a store given, then a lost answer): show what is there now.
            await load()
            return Self.text(error)
        }
        await load()
        return nil
    }

    private static func text(_ error: Error) -> String { (error as? NetworkError)?.errorDescription ?? error.localizedDescription }
}
