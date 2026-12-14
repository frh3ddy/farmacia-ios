import Foundation

/// The answer to `POST /inventory/receivings/:id/reverse` ("Deshacer" after a receiving, within 60 minutes while
/// nothing else touched the lot). Refusals come as `NetworkError.refused` with RECEIVING_REVERSAL_EXPIRED or
/// RECEIVING_ALREADY_USED; branch on the code, show the API's message.
public struct ReceivingReversalResponse: Decodable, Equatable, Sendable {
    public struct Reversal: Decodable, Equatable, Sendable {
        public let receivingId: String
        public let productId: String
        public let locationId: String
        public let quantity: Int
        /// A retry after success: also a success.
        public let alreadyReversed: Bool
        /// Stock on hand at the store after the undo.
        public let inventoryTotal: Int
        /// Absent when the receiving never reached Square: not a failure.
        public let squareSync: SquareSync?

        public struct SquareSync: Decodable, Equatable, Sendable {
            public let synced: Bool
            public let error: String?
        }

        /// Square refused the decrease; the undo stands, the store's Square stock is off by `quantity`.
        public var squareFailed: Bool { squareSync?.synced == false }
    }
    /// The API's Spanish line ("Recepción deshecha (sincronizado con Square)"): the toast text; show it, never branch on it.
    public let message: String?
    public let data: Reversal
}

/// What the "Deshacer" toast does with the server's answer. Branches on the refusal `code`, never the message.
public enum ReceivingReversalOutcome: Equatable, Sendable {
    /// Reversed (or already was, on a retry). `squareFailed`: the undo stands but Square's stock is off.
    case undone(message: String?, squareFailed: Bool)
    /// RECEIVING_REVERSAL_EXPIRED: past the hour.
    case tooLate(String)
    /// RECEIVING_ALREADY_USED: a sale, transfer, adjustment or opened piece touched the lot.
    case alreadyUsed(String)
    /// Offline, server error, anything else: try again.
    case failed(String)

    public init(response: ReceivingReversalResponse) {
        self = .undone(message: response.message, squareFailed: response.data.squareFailed)
    }

    public init(error: Error, fallback: String) {
        if case NetworkError.refused(let refusal) = error {
            switch refusal.code {
            case "RECEIVING_REVERSAL_EXPIRED": self = .tooLate(refusal.message); return
            case "RECEIVING_ALREADY_USED": self = .alreadyUsed(refusal.message); return
            default: break
            }
        }
        if let error = error as? NetworkError, let reason = error.errorDescription {
            self = .failed(reason)
        } else {
            self = .failed(fallback)
        }
    }

    /// The text to show; empty for a plain success with no message.
    public var message: String {
        switch self {
        case .undone(let message, _): message ?? ""
        case .tooLate(let m), .alreadyUsed(let m), .failed(let m): m
        }
    }

    /// The button is done: undone, or the server said it never can be. A failure keeps it for another try.
    public var endsOffer: Bool {
        if case .failed = self { return false }
        return true
    }

    /// Server rule: one hour from the receiving. The server's clock decides; this only hides a button that's surely dead.
    public static let windowMinutes = 60

    public static func isOffered(receivedAt: Date, now: Date = Date()) -> Bool {
        now.timeIntervalSince(receivedAt) <= Double(windowMinutes) * 60
    }
}
