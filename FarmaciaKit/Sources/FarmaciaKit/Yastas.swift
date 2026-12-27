import Foundation

// MARK: - Yastás
//
// The store's Yastás account: its balance, the withdrawals handed out in cash, transfers between stores and the
// commissions Yastás reports. Charges come from Square; the server books them (ops `yastas.service.ts`).

public struct YastasWallet: Decodable, Sendable {
    public let balance: Decimal
    let updatedAt: Date?

    private enum CodingKeys: String, CodingKey { case balance, updatedAt }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        balance = try c.decodeMoney(forKey: .balance)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt).flatMap(ExpenseRecord.timestamp)
    }

    public var balanceText: String { ExpenseFormat.money(balance) }

    public func updatedText(now: Date = Date(), timeZone: TimeZone = .current) -> String? {
        guard let updatedAt else { return nil }
        let day = DisplayDate.relative(updatedAt, now: now, timeZone: timeZone)
        let text = day == "hoy" || day == "ayer" ? day : StoreDay.today(now: updatedAt).shortText
        return "Último movimiento: \(text), \(DisplayDate.time(updatedAt, timeZone: timeZone))"
    }

    /// Top-ups can't be recorded yet (ops yastas-float-top-up epic), so the balance drifts below the real one.
    public var warning: String? {
        balance < 0 ? "El saldo está en negativo: puede faltar una recarga que aquí todavía no se puede registrar. El saldo real es el del portal de Yastás." : nil
    }
}

// MARK: Operations

public struct YastasOperation: Decodable, Sendable {
    let id: String
    let employeeId: String
    let direction: String
    let faceAmount: Decimal
    let reference: String?
    let occurredAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, employeeId, direction, faceAmount, occurredAt, reference = "yastasReceiptRef"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        employeeId = try c.decode(String.self, forKey: .employeeId)
        direction = try c.decode(String.self, forKey: .direction)
        faceAmount = try c.decodeMoney(forKey: .faceAmount)
        reference = try c.decodeIfPresent(String.self, forKey: .reference)
        let text = try c.decode(String.self, forKey: .occurredAt)
        guard let date = ExpenseRecord.timestamp(text) else {
            throw DecodingError.dataCorruptedError(forKey: .occurredAt, in: c, debugDescription: "Not a date: \(text)")
        }
        occurredAt = date
    }
}

public enum YastasOperations {
    public struct Row: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let detail: String
        /// Signed as it moves the balance: a charge takes from it, a withdrawal adds to it.
        public let amountText: String
        public let isWithdrawal: Bool
    }

    public struct Day: Identifiable, Equatable, Sendable {
        public let title: String
        public let rows: [Row]
        public var id: String { title }
    }

    /// `names` by employee id: only who may see the team has them all.
    public static func days(_ operations: [YastasOperation], names: [String: String], now: Date = Date(), timeZone: TimeZone = .current) -> [Day] {
        let calendar = StoreMovements.calendar(timeZone)
        return Dictionary(grouping: operations) { calendar.startOfDay(for: $0.occurredAt) }
            .sorted { $0.key > $1.key }
            .map { day, operations in
                let name = DisplayDate.weekday(day, timeZone: timeZone)
                let back = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: now)).day
                let title = back == 0 ? "Hoy · \(name)" : back == 1 ? "Ayer · \(name)" : name.prefix(1).uppercased() + name.dropFirst()
                return Day(title: title, rows: operations.sorted { $0.occurredAt > $1.occurredAt }.map { row($0, names, timeZone) })
            }
    }

    private static func row(_ o: YastasOperation, _ names: [String: String], _ timeZone: TimeZone) -> Row {
        let (title, sign) = switch o.direction {
        case "IN": ("Cobro", "−")
        case "OUT": ("Retiro", "+")
        default: ("Movimiento", "")
        }
        let parts = [DisplayDate.time(o.occurredAt, timeZone: timeZone), names[o.employeeId], o.reference.map { "Ref. \($0)" }]
        return Row(id: o.id, title: title, detail: parts.compactMap { $0 }.joined(separator: " · "),
                   amountText: sign + ExpenseFormat.money(o.faceAmount), isWithdrawal: o.direction == "OUT")
    }
}

// MARK: Forms

public struct YastasWithdrawalDraft: Sendable {
    public struct Request: Encodable, Sendable {
        let locationId: String
        let faceAmount: Decimal
        let yastasReceiptRef: String?
    }

    public var amountText = ""
    public var reference = ""
    private let locationId: String

    public init(locationId: String) { self.locationId = locationId }

    private var amount: Decimal? { ExpenseDraft.amount(from: amountText) }

    /// Nil until it can be saved, as in the other forms.
    public var request: Request? {
        let reference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        return amount.map { Request(locationId: locationId, faceAmount: $0, yastasReceiptRef: reference.isEmpty ? nil : reference) }
    }

    public var toast: String { "Retiro de \(ExpenseFormat.money(amount ?? 0)) registrado." }
}

public struct YastasTransferDraft: Sendable {
    public struct Store: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    public struct Request: Encodable, Sendable {
        let fromLocationId: String
        let toLocationId: String
        let amount: Decimal
    }

    public var amountText = ""
    public var toLocationId: String?
    public let stores: [Store]
    private let fromLocationId: String
    private let balance: Decimal

    /// `stores`: the other ones.
    public init(fromLocationId: String, balance: Decimal, stores: [Store]) {
        self.fromLocationId = fromLocationId
        self.balance = balance
        self.stores = stores
        toLocationId = stores.count == 1 ? stores[0].id : nil
    }

    private var amount: Decimal? { ExpenseDraft.amount(from: amountText) }
    private var storeName: String { stores.first { $0.id == toLocationId }?.name ?? "la otra sucursal" }
    public var isOverBalance: Bool { (amount ?? 0) > balance }

    public var request: Request? {
        guard let amount, let toLocationId, !isOverBalance else { return nil }
        return Request(fromLocationId: fromLocationId, toLocationId: toLocationId, amount: amount)
    }

    public var hint: String {
        if balance <= 0 { return "No hay saldo para transferir." }
        if isOverBalance { return "Solo hay \(ExpenseFormat.money(balance)) de saldo aquí." }
        guard let amount else { return "Hay \(ExpenseFormat.money(balance)) de saldo aquí." }
        return "Quedan \(ExpenseFormat.money(balance - amount)) aquí. \(storeName.prefix(1).uppercased() + storeName.dropFirst()) lo recibe al momento."
    }

    /// The API's 404: the other store has no opening balance.
    public var missingWalletText: String {
        "\(storeName.prefix(1).uppercased() + storeName.dropFirst()) todavía no tiene saldo inicial en Yastás. El dueño tiene que registrarlo primero."
    }

    public var toast: String { "Transferimos \(ExpenseFormat.money(amount ?? 0)) a \(storeName)." }
}

public struct YastasOpeningDraft: Sendable {
    public struct Request: Encodable, Sendable { let amount: Decimal }

    public var amountText = ""
    public init() {}

    public var request: Request? { ExpenseDraft.amount(from: amountText).map(Request.init) }
}

// MARK: Commissions

public struct YastasCommission: Decodable, Identifiable, Sendable {
    public let id: String
    public let amountText: String
    public let periodText: String
    public let notes: String?
    public let isConfirmed: Bool

    private enum CodingKeys: String, CodingKey { case id, periodStart, periodEnd, amountEarned, status, notes }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        amountText = ExpenseFormat.money(try c.decodeMoney(forKey: .amountEarned))
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        isConfirmed = try c.decode(String.self, forKey: .status) == "CONFIRMED"
        // Saved as UTC midnight of the day: the day is the text's own, not the phone's.
        let days = try [CodingKeys.periodStart, .periodEnd].map { key in
            let text = String(try c.decode(String.self, forKey: key).prefix(10))
            guard let day = StoreDay(text) else {
                throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "Not a day: \(text)")
            }
            return day.shortText
        }
        periodText = days[0] == days[1] ? days[0] : "\(days[0]) – \(days[1])"
    }

    public static func pendingBadge(_ commissions: [YastasCommission]) -> MoreMenu.Badge? {
        let count = commissions.filter { !$0.isConfirmed }.count
        return count > 0 ? .init(text: "\(count) por confirmar", tone: .caution) : nil
    }
}

public struct YastasCommissionDraft: Sendable {
    public struct Request: Encodable, Sendable {
        let locationId: String
        let periodStart: String
        let periodEnd: String
        let amountEarned: Decimal
        let notes: String?
    }

    public var amountText = ""
    public var from: StoreDay
    public var to: StoreDay
    public var notes = ""
    private let locationId: String
    private let today: StoreDay

    public init(locationId: String, today: StoreDay) {
        self.locationId = locationId
        self.today = today
        from = today
        to = today
    }

    public var problem: String? {
        if from > to { return "El fin del periodo no puede ser antes del inicio." }
        return to > today ? "El periodo todavía no termina." : nil
    }

    public var request: Request? {
        guard problem == nil, let amount = ExpenseDraft.amount(from: amountText) else { return nil }
        let notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        return Request(locationId: locationId, periodStart: from.string, periodEnd: to.string, amountEarned: amount, notes: notes.isEmpty ? nil : notes)
    }

    public var toast: String { "Comisión de \(ExpenseFormat.money(ExpenseDraft.amount(from: amountText) ?? 0)) registrada." }
}

public struct YastasConfirmation: Encodable, Sendable {
    let status = "CONFIRMED"
    let reportedAt: String

    private enum CodingKeys: String, CodingKey { case status, reportedAt }

    public init(now: Date = Date()) { reportedAt = ISO8601DateFormatter().string(from: now) }
}

// MARK: Who, and what went wrong

public struct YastasAccess: Sendable {
    public let canTransfer: Bool
    /// The cashier sees only the period's sales, so no commissions.
    public let seesCommissions: Bool
    public let canSetOpening: Bool
    /// GET /employees is for the owner and the manager.
    public let seesTeam: Bool

    public init(role: StaffRole, storeCount: Int) {
        seesCommissions = role == .owner || role == .manager || role == .accountant
        canTransfer = seesCommissions && storeCount > 1
        canSetOpening = role == .owner
        seesTeam = role == .owner || role == .manager
    }
}

public enum YastasError {
    /// The API takes no request id, so repeating one whose answer was lost could book it twice.
    public static func text(_ error: Error, notFound: String = "No se encontró. Actualiza la pantalla e intenta de nuevo.") -> String {
        switch error as? NetworkError {
        case .httpError(statusCode: 404, _): notFound
        // Also how a connection lost halfway is reported.
        case .networkUnavailable, .timeout, .serverError, .noData, .decodingError, .unknown, nil:
            "No supimos si se guardó. Revisa el saldo y los movimientos antes de repetirlo."
        case let known?: known.errorDescription ?? "No se pudo guardar. Intenta de nuevo."
        }
    }

    /// The store has no opening balance yet.
    public static func isMissingWallet(_ error: Error) -> Bool {
        if case .httpError(statusCode: 404, _)? = error as? NetworkError { true } else { false }
    }
}
