import Foundation
import FarmaciaKit

// MARK: - API Client

final class APIClient {
    
    // MARK: - Singleton
    
    static let shared = APIClient()
    
    // MARK: - Properties
    
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    
    // Auth tokens (managed by AuthManager)
    var deviceToken: String?
    var sessionToken: String?

    /// Told when any refused request means the session ended or the device was revoked.
    var onAuthTransition: (@MainActor (AuthTransition) -> Void)?
    
    // MARK: - Initialization
    
    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        
        self.session = URLSession(configuration: configuration)
        
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
        // Note: Backend returns camelCase keys, not snake_case
        // self.decoder.keyDecodingStrategy = .convertFromSnakeCase
        
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        // Note: Backend expects camelCase keys, not snake_case
        // self.encoder.keyEncodingStrategy = .convertToSnakeCase
    }
    
    // MARK: - Public Methods
    
    /// Performs an API request with automatic token handling
    func request<T: Decodable>(
        endpoint: APIEndpoint,
        body: Encodable? = nil,
        queryParams: [String: String]? = nil,
        extraQueryItems: [URLQueryItem] = []
    ) async throws -> T {
        let request = try buildRequest(
            endpoint: endpoint,
            body: body,
            queryParams: queryParams,
            extraQueryItems: extraQueryItems
        )
        
        return try await perform(request)
    }
    
    /// Performs an API request that returns void
    func requestVoid(
        endpoint: APIEndpoint,
        body: Encodable? = nil,
        queryParams: [String: String]? = nil
    ) async throws {
        let request = try buildRequest(
            endpoint: endpoint,
            body: body,
            queryParams: queryParams
        )
        
        let _: EmptyResponse = try await perform(request)
    }
    
    /// Uploads an image via multipart/form-data
    func uploadImage<T: Decodable>(
        endpoint: APIEndpoint,
        imageData: Data,
        filename: String = "image.jpg",
        mimeType: String = "image/jpeg"
    ) async throws -> T {
        let urlString = AppConfiguration.apiBaseURL + endpoint.path
        
        guard let url = URL(string: urlString) else {
            throw NetworkError.invalidURL
        }
        
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("FarmaciaApp/\(AppConfiguration.appVersion)", forHTTPHeaderField: "User-Agent")
        
        // Auth headers
        if endpoint.requiresDeviceToken, let deviceToken = deviceToken {
            request.setValue("Bearer \(deviceToken)", forHTTPHeaderField: "Authorization")
        }
        if endpoint.requiresSessionToken, let sessionToken = sessionToken {
            request.setValue(sessionToken, forHTTPHeaderField: "X-Session-Token")
        }
        
        // Build multipart body
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"image\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body
        
        return try await perform(request)
    }
    
    /// Replays a queued write during an offline-queue flush. Retries transient
    /// server errors like a live request, but — unlike `perform` — never
    /// re-queues on a connectivity failure; OfflineQueueManager owns that
    /// decision (stop flushing, leave the rest queued) to avoid double-queuing
    /// the item it's already replaying.
    /// `sessionToken` is the queued item's author's, taken when the flush checked
    /// who's logged in (never whatever session is current by the time it's sent).
    /// Returns what the offline queue needs from the response (a created
    /// product's id, for its stored photo); reading it never fails the replay.
    @discardableResult
    func replay(method: String, path: String, bodyData: Data?, sessionToken: String) async throws -> ReplayedWrite {
        let urlString = AppConfiguration.apiBaseURL + path
        guard let url = URL(string: urlString) else { throw NetworkError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("FarmaciaApp/\(AppConfiguration.appVersion)", forHTTPHeaderField: "User-Agent")
        if let deviceToken {
            request.setValue("Bearer \(deviceToken)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(sessionToken, forHTTPHeaderField: "X-Session-Token")
        request.httpBody = bodyData

        let replayed: ReplayedWrite = try await RetryPolicy.withBackoff {
            try await self.executeOnce(request)
        }
        return replayed
    }

    // MARK: - Private Methods

    private func buildRequest(
        endpoint: APIEndpoint,
        body: Encodable?,
        queryParams: [String: String]?,
        extraQueryItems: [URLQueryItem] = []
    ) throws -> URLRequest {
        // Build URL
        var urlString = AppConfiguration.apiBaseURL + endpoint.path
        
        if !(queryParams ?? [:]).isEmpty || !extraQueryItems.isEmpty {
            var components = URLComponents(string: urlString)
            // `extraQueryItems` carries repeated params (attr=Key:Value) a dictionary can't hold.
            components?.queryItems = (queryParams ?? [:]).map { URLQueryItem(name: $0.key, value: $0.value) } + extraQueryItems
            urlString = components?.url?.absoluteString ?? urlString
        }
        
        guard let url = URL(string: urlString) else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        
        // Headers
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("FarmaciaApp/\(AppConfiguration.appVersion)", forHTTPHeaderField: "User-Agent")
        
        // Auth headers
        if endpoint.requiresDeviceToken, let deviceToken = deviceToken {
            request.setValue("Bearer \(deviceToken)", forHTTPHeaderField: "Authorization")
        }
        
        if endpoint.requiresSessionToken, let sessionToken = sessionToken {
            request.setValue(sessionToken, forHTTPHeaderField: "X-Session-Token")
        }
        
        // Body
        if let body = body {
            do {
                request.httpBody = try encoder.encode(body)
            } catch {
                throw NetworkError.encodingError(error)
            }
        }
        
        return request
    }
    
    /// Live request path: retries transient server errors, and — for
    /// mutating JSON requests only — auto-queues on a connectivity failure
    /// instead of surfacing a hard error, so the caller can dismiss its form
    /// as accepted and the write syncs automatically on reconnect.
    private func perform<T: Decodable>(_ request: URLRequest) async throws -> T {
        do {
            return try await RetryPolicy.withBackoff(
                maxAttempts: RetryPolicy.attempts(method: request.httpMethod ?? "GET", path: request.url?.path ?? "")) {
                try await self.executeOnce(request)
            }
        } catch let error as NetworkError {
            // Only replay-safe writes queue (OfflineReplay); if storing fails, the
            // caller gets the real error rather than "saved, will sync".
            if isConnectivityFailure(error), await enqueueForSync(request) {
                throw NetworkError.queuedForSync
            }
            throw error
        }
    }

    private func isConnectivityFailure(_ error: NetworkError) -> Bool {
        switch error {
        case .networkUnavailable, .timeout:
            return true
        default:
            return false
        }
    }

    /// Queues the write if it's replay-safe (OfflineReplay: creates the server dedups
    /// by clientRequestId — never auth, employee, edit or delete calls). True if stored.
    private func enqueueForSync(_ request: URLRequest) async -> Bool {
        guard let method = request.httpMethod, let path = request.url?.path,
              OfflineReplay.isReplaySafe(method: method, path: path) else { return false }
        return await OfflineQueueManager.shared.enqueue(method: method, path: path, bodyData: request.httpBody)
    }

    private func executeOnce<T: Decodable>(_ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost:
                throw NetworkError.networkUnavailable
            case .timedOut:
                throw NetworkError.timeout
            case .cancelled:
                throw NetworkError.cancelled
            default:
                throw NetworkError.unknown(error)
            }
        } catch {
            throw NetworkError.unknown(error)
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError.noData
        }
        
        // Log for debugging
        #if DEBUG
        print("[\(request.httpMethod ?? "?")] \(request.url?.absoluteString ?? "")")
        print("Status: \(httpResponse.statusCode)")
        if let bodyString = String(data: data, encoding: .utf8) {
            print("Response: \(bodyString.prefix(500))")
        }
        #endif
        
        // Handle HTTP errors
        if let error = NetworkError.from(statusCode: httpResponse.statusCode, body: data) {
            let transition = AuthTransition.after(
                AuthErrorCode.resolve(body: data),
                requestSessionToken: request.value(forHTTPHeaderField: "X-Session-Token"),
                currentSessionToken: sessionToken
            )
            if transition != .none, let onAuthTransition {
                await onAuthTransition(transition)
            }
            throw error
        }
        
        // Decode response
        do {
            // First, try direct decoding (for responses like {success, message} without data wrapper)
            return try decoder.decode(T.self, from: data)
        } catch {
            // If direct decode fails, try wrapped response format {success, data: T}
            do {
                let wrappedResponse = try decoder.decode(APIResponse<T>.self, from: data)
                if wrappedResponse.success, let responseData = wrappedResponse.data {
                    return responseData
                } else if !wrappedResponse.success, let error = wrappedResponse.error ?? wrappedResponse.message {
                    // Only throw error if success is false
                    throw NetworkError.serverError(message: error)
                }
                // If success is true but no data, fall through to error
            } catch let networkError as NetworkError {
                throw networkError
            } catch {
                // Both decoding attempts failed
            }
            
            throw NetworkError.decodingError(error)
        }
    }
}

// MARK: - Request Bodies

struct DeviceActivationRequest: Encodable {
    let email: String
    let password: String
    let deviceName: String
    let deviceType: String
}

struct PINLoginRequest: Encodable {
    let pin: String
}

struct SwitchLocationRequest: Encodable {
    let locationId: String
}

// Employee request types are defined in Employee.swift

// Receive and adjustment request types live in FarmaciaKit

struct CreateExpenseRequest: Encodable {
    let locationId: String
    let type: String
    let amount: Double
    let date: String  // Date-only string in YYYY-MM-DD format
    let description: String?
    let vendor: String?
    let reference: String?
    let isPaid: Bool?
    let paidAt: Date?
    let notes: String?
    let createdBy: String?
    // Dedup key for safe offline-queue replay — see OfflineQueueManager.
    let clientRequestId: String
}

struct UpdateExpenseRequest: Encodable {
    let type: String?
    let amount: Double?
    let date: String?  // Date-only string in YYYY-MM-DD format
    let description: String?
    let vendor: String?
    let reference: String?
    let isPaid: Bool?
    let paidAt: Date?
    let notes: String?
}

// MARK: - Store Stock

extension APIClient {
    /// Every store's stock of a product. Empty when offline or the fetch fails:
    /// the section hides rather than showing an error or stale numbers.
    func storeStock(productId: String) async -> [StoreStock] {
        let response: StoreStockResponse? = try? await request(endpoint: .productStock(productId: productId))
        return response?.data ?? []
    }

    /// nil when the request fails: the card shows nothing rather than an error.
    func busyHours(locationId: String, days: Int = 90) async -> BusyHours.Response? {
        try? await request(endpoint: .busyHoursReport, queryParams: ["locationId": locationId, "days": String(days)])
    }
}

// MARK: - Nuevo gasto (S22)

private struct CreatedExpenseEnvelope: Decodable { let data: ExpenseRecord }
private struct CreatedRuleEnvelope: Decodable { let data: RecurringRule }

extension APIClient {
    /// POST /expenses. The body is built by the caller (S22 step 3).
    func createExpense<Body: Encodable>(_ body: Body) async throws -> ExpenseRecord {
        let response: CreatedExpenseEnvelope = try await request(endpoint: .createExpense, body: body)
        return response.data
    }

    /// POST /expenses/payroll: one PAYROLL expense per store the person worked at, split by Square minutes.
    /// `locationId` (ops ask 25) books only that store's part once the server supports it; leave it in the body.
    func createPayrollExpense<Body: Encodable>(_ body: Body) async throws -> [ExpenseRecord] {
        let response: PayResponse = try await request(endpoint: .createPayrollExpense, body: body)
        return response.data.expenses
    }

    /// POST /expenses/recurring (owner, accountant).
    func createRecurringRule<Body: Encodable>(_ body: Body) async throws -> RecurringRule {
        let response: CreatedRuleEnvelope = try await request(endpoint: .createRecurringExpense, body: body)
        return response.data
    }

    /// The newest paid expense of a type, for "La última vez". nil when there is none.
    func lastExpense(type: ExpenseCategory, locationId: String?, general: Bool = false) async throws -> ExpenseRecord? {
        let response: ExpenseListEnvelope = try await request(
            endpoint: .listExpenses,
            queryParams: ExpenseQuery.last(type: type, locationId: locationId, general: general))
        return response.data.first
    }

    func teamMembers() async throws -> [TeamMemberRecord] {
        let response: TeamMembersEnvelope = try await request(endpoint: .laborTeamMembers)
        return response.data
    }

    /// One person's hours and cost for a week (Monday to Sunday), per store.
    func payrollSummary(teamMemberId: String, week: ClosedRange<StoreDay>, locationId: String? = nil) async throws -> PayrollSummaryRecord {
        var query = ["teamMemberId": teamMemberId, "startDate": week.lowerBound.string, "endDate": week.upperBound.string]
        if let locationId { query["locationId"] = locationId }
        let response: PayrollSummaryEnvelope = try await request(endpoint: .laborPayrollSummary, queryParams: query)
        return response.data
    }
}

// MARK: - Recurrentes (S23)

private struct RecurringRuleEnvelope: Decodable { let data: RecurringRule }

extension APIClient {
    /// GET /expenses/recurring: one store's rules, or the general ones (owner, accountant).
    func recurringRules(locationId: String?, general: Bool = false) async throws -> [RecurringRule] {
        let response: RecurringRulesEnvelope = try await request(
            endpoint: .recurringExpenses, queryParams: ExpenseQuery.rules(locationId: locationId, general: general))
        return response.data
    }

    /// GET /expenses/upcoming: unpaid occurrences up to today + days, overdue included.
    func upcoming(locationId: String?, general: Bool = false, days: Int) async throws -> UpcomingResponse {
        try await request(endpoint: .upcomingExpenses,
                          queryParams: ExpenseQuery.upcoming(locationId: locationId, general: general, days: days))
    }

    /// PUT /expenses/recurring/:id with the changed fields only (owner, accountant).
    func updateRecurringRule(id: String, _ body: RecurringRuleBody) async throws -> RecurringRule {
        let response: RecurringRuleEnvelope = try await request(endpoint: .updateRecurringExpense(id: id), body: body)
        return response.data
    }

    /// DELETE /expenses/recurring/:id: its payments stay in Gastos, unlinked.
    func deleteRecurringRule(id: String) async throws {
        try await requestVoid(endpoint: .deleteRecurringExpense(id: id))
    }

    /// GET /expenses/payroll-config (owner, accountant): one row per person, business-wide.
    func payrollConfig() async throws -> [PayrollConfigRow] {
        let response: PayrollConfigEnvelope = try await request(endpoint: .payrollConfig)
        return response.data
    }

    /// PUT /expenses/payroll-config with the changed people only.
    func setPayrollConfig(_ changes: [PayrollConfigChange]) async throws {
        let _: PayrollConfigEnvelope = try await request(endpoint: .updatePayrollConfig, body: changes)
    }
}

// MARK: - Nómina (S24)

extension APIClient {
    /// GET /labor/active-shifts: who is clocked in now. nil `locationId` = every store (owner only).
    func activeShifts(locationId: String?) async throws -> [ActiveShiftRecord] {
        let response: ActiveShiftsEnvelope = try await request(
            endpoint: .laborActiveShifts, queryParams: locationId.map { ["locationId": $0] })
        return response.data
    }

    /// PUT /labor/shifts/:id with only the changed times (owner, manager). Never queued offline.
    func updateShift(id: String, _ body: ShiftUpdateBody) async throws -> PayrollSummaryRecord.Shift {
        let response: ShiftEnvelope = try await request(endpoint: .laborUpdateShift(id: id), body: body)
        return response.data
    }

    /// DELETE /labor/shifts/:id (owner, manager).
    func deleteShift(id: String) async throws {
        try await requestVoid(endpoint: .laborDeleteShift(id: id))
    }
}
