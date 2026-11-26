import Foundation

// MARK: - Pay toast (S21 step 9, D4) — stub

public enum PayToast {
    public static func text(name: String, booked: [ExpenseRecord], storeId: String?, locationNames: [String: String]) -> String { "" }
}

extension NetworkError {
    public var isAlreadyRegistered: Bool { false }
}
