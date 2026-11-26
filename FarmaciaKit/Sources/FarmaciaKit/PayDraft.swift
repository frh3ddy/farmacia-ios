import Foundation

// MARK: - Pay draft (S21 step 6) — stub

public struct PayRequest: Encodable, Equatable, Sendable {
    public struct Person: Encodable, Equatable, Sendable { public let teamMemberId: String }
    public var date: String
    public var amount: Decimal?
    public var reference: String?
    public var clientRequestId: String
    public var people: [Person]?
    public var includeOtherStores: Bool?
    public var periodStart: String?
    public var periodEnd: String?
}

public struct PayDraft {
    public struct PersonRow: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let facts: String
        public let amountText: String
        public let isOn: Bool
        public let hasOther: Bool
        public let joined: Bool
        public let otherTitle: String
        public let otherHint: String
    }

    public var amountInput = ""
    public var reference = ""
    public private(set) var payDate: StoreDay
    public private(set) var periodFrom: StoreDay
    public private(set) var periodTo: StoreDay

    public init(_ u: UpcomingExpense, rule: RecurringRule?, storeName: String, today: StoreDay, canJoinOtherStores: Bool,
                clientRequestId: String = UUID().uuidString) {
        payDate = today
        periodFrom = today
        periodTo = today
    }

    public var title: String { "" }
    public var subtitle: String { "" }
    public var editsAmount: Bool { true }
    public var amountText: String { "" }
    public var amountNote: String { "" }
    public var typedAmount: Decimal? { nil }
    public var isBill: Bool { true }
    public var periodText: String { "" }
    public var periodHint: String { "" }
    public var periodToggleLabel: String { "" }
    public var people: [PersonRow] {
        (0..<4).map { PersonRow(id: "\($0)", name: "", facts: "", amountText: "", isOn: false, hasOther: false, joined: false, otherTitle: "", otherHint: "") }
    }
    public var payrollNote: String { "" }
    public var payLabel: String { "" }
    public var canPay: Bool { true }
    public var requests: [PayRequest] { [PayRequest(date: "", clientRequestId: ""), PayRequest(date: "", clientRequestId: "")] }

    public mutating func setPayDate(_ day: StoreDay) {}
    public mutating func setPeriod(from: StoreDay, to: StoreDay) {}
    public mutating func useDefaultPeriod() {}
    public mutating func togglePerson(_ id: String) {}
    public mutating func toggleJoin(_ id: String) {}
}
