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
    public let data: Reversal
}
