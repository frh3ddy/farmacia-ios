import Foundation

// MARK: - Yastás
//
// The store's Yastás account: its balance, top-ups, the withdrawals handed out in cash, transfers between stores and the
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

    public func warning(canLoad: Bool) -> String? {
        guard balance < 0 else { return nil }
        return "El saldo está en negativo: falta registrar una recarga. "
            + (canLoad ? "El saldo real es el del portal de Yastás." : "Avisa al dueño o al encargado.")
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

/// What moved the balance: the only place top-ups and transfers are listed.
public struct YastasMovement: Decodable, Sendable {
    struct Transfer: Decodable { let fromLocationId: String, toLocationId: String }

    let id: String
    let type: String
    /// Signed, as it moved the balance.
    let amount: Decimal
    let createdAt: Date
    let createdBy: String?
    let transfer: Transfer?

    private enum CodingKeys: String, CodingKey { case id, type, amount, createdAt, createdBy, transfer }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        amount = try c.decodeMoney(forKey: .amount)
        createdBy = try c.decodeIfPresent(String.self, forKey: .createdBy)
        transfer = try c.decodeIfPresent(Transfer.self, forKey: .transfer)
        let text = try c.decode(String.self, forKey: .createdAt)
        guard let date = ExpenseRecord.timestamp(text) else {
            throw DecodingError.dataCorruptedError(forKey: .createdAt, in: c, debugDescription: "Not a date: \(text)")
        }
        createdAt = date
    }
}

public enum YastasOperations {
    public struct Row: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let detail: String
        /// Signed as it moves the balance: a charge takes from it, a withdrawal adds to it.
        public let amountText: String
        public let raises: Bool
    }

    public struct Day: Identifiable, Equatable, Sendable {
        public let title: String
        public let rows: [Row]
        public var id: String { title }
    }

    /// Charges and withdrawals come from `operations` (their own time and ticket), the rest from `movements`, which books
    /// those too. `names` by employee id: only who may see the team has them all. `stores`: names by store id.
    // ponytail: each list is the server's newest 200, so the oldest days can lack a top-up; page both if that matters.
    public static func days(_ operations: [YastasOperation], movements: [YastasMovement] = [], names: [String: String],
                            stores: [String: String] = [:], now: Date = Date(), timeZone: TimeZone = .current) -> [Day] {
        let calendar = StoreMovements.calendar(timeZone)
        let rows = operations.map { ($0.occurredAt, row($0, names: names, timeZone: timeZone)) }
            + movements.filter { !$0.type.hasPrefix("OPERATION_") }.map { ($0.createdAt, row($0, names: names, stores: stores, timeZone: timeZone)) }
        return Dictionary(grouping: rows) { calendar.startOfDay(for: $0.0) }
            .sorted { $0.key > $1.key }
            .map { day, rows in
                let name = DisplayDate.weekday(day, timeZone: timeZone)
                let back = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: now)).day
                let title = back == 0 ? "Hoy · \(name)" : back == 1 ? "Ayer · \(name)" : name.prefix(1).uppercased() + name.dropFirst()
                return Day(title: title, rows: rows.sorted { $0.0 > $1.0 }.map(\.1))
            }
    }

    private static func row(_ o: YastasOperation, names: [String: String], timeZone: TimeZone) -> Row {
        let (title, sign) = switch o.direction {
        case "IN": ("Cobro", "−")
        case "OUT": ("Retiro", "+")
        default: ("Movimiento", "")
        }
        let parts = [DisplayDate.time(o.occurredAt, timeZone: timeZone), names[o.employeeId], o.reference.map { "Ref. \($0)" }]
        return Row(id: o.id, title: title, detail: parts.compactMap { $0 }.joined(separator: " · "),
                   amountText: sign + ExpenseFormat.money(o.faceAmount), raises: o.direction == "OUT")
    }

    private static func row(_ m: YastasMovement, names: [String: String], stores: [String: String], timeZone: TimeZone) -> Row {
        let title = switch m.type {
        case "LOAD": "Recarga"
        case "OPENING_BALANCE": "Saldo inicial"
        case "TRANSFER_OUT": "Transferencia a " + (m.transfer.flatMap { stores[$0.toLocationId] } ?? "otra sucursal")
        case "TRANSFER_IN": "Transferencia de " + (m.transfer.flatMap { stores[$0.fromLocationId] } ?? "otra sucursal")
        default: "Movimiento"
        }
        let parts = [DisplayDate.time(m.createdAt, timeZone: timeZone), m.createdBy.flatMap { names[$0] }]
        return Row(id: m.id, title: title, detail: parts.compactMap { $0 }.joined(separator: " · "),
                   amountText: (m.amount > 0 ? "+" : m.amount < 0 ? "−" : "") + ExpenseFormat.money(abs(m.amount)), raises: m.amount > 0)
    }
}

// MARK: Forms

public struct YastasWithdrawalDraft: Sendable {
    public struct Request: Encodable, Sendable {
        let locationId: String
        let faceAmount: Decimal
        let yastasReceiptRef: String?
        let clientRequestId: String
    }

    public var amountText = ""
    public var reference = ""
    private let locationId: String
    /// The same for this form until it closes, so sending it again can't book it twice.
    private let requestId = UUID().uuidString

    public init(locationId: String) { self.locationId = locationId }

    private var amount: Decimal? { ExpenseDraft.amount(from: amountText) }

    /// Nil until it can be saved, as in the other forms.
    public var request: Request? {
        let reference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        return amount.map { Request(locationId: locationId, faceAmount: $0, yastasReceiptRef: reference.isEmpty ? nil : reference, clientRequestId: requestId) }
    }

    public var toast: String { "Retiro de \(ExpenseFormat.money(amount ?? 0)) registrado." }
}

/// Balance bought from Yastás.
public struct YastasLoadDraft: Sendable {
    public struct Request: Encodable, Sendable {
        let locationId: String
        let amount: Decimal
        let clientRequestId: String
    }

    public var amountText = ""
    private let locationId: String
    private let requestId = UUID().uuidString

    public init(locationId: String) { self.locationId = locationId }

    private var amount: Decimal? { ExpenseDraft.amount(from: amountText) }
    public var request: Request? { amount.map { Request(locationId: locationId, amount: $0, clientRequestId: requestId) } }
    public var toast: String { "Recarga de \(ExpenseFormat.money(amount ?? 0)) registrada." }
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
        let clientRequestId: String
    }

    public var amountText = ""
    public var toLocationId: String?
    public let stores: [Store]
    private let fromLocationId: String
    private let requestId = UUID().uuidString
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
        return Request(fromLocationId: fromLocationId, toLocationId: toLocationId, amount: amount, clientRequestId: requestId)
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

    public static let conflictText = "Esta sucursal ya tiene saldo inicial. Cierra esta ventana para verlo."

    public var amountText = ""
    public init() {}

    /// Zero is a real balance here; the other amounts need more.
    public var request: Request? {
        if amountText.range(of: #"^\s*\$?0+(\.0{1,2})?\s*$"#, options: .regularExpression) != nil { return Request(amount: 0) }
        return ExpenseDraft.amount(from: amountText).map(Request.init)
    }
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
        let clientRequestId: String
    }

    public var amountText = ""
    public var from: StoreDay
    public var to: StoreDay
    public var notes = ""
    private let locationId: String
    private let today: StoreDay
    private let requestId = UUID().uuidString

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
        return Request(locationId: locationId, periodStart: from.string, periodEnd: to.string, amountEarned: amount, notes: notes.isEmpty ? nil : notes,
                       clientRequestId: requestId)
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
    public let canLoad: Bool
    /// The cashier sees only the period's sales, so no commissions.
    public let seesCommissions: Bool
    public let canSetOpening: Bool
    /// GET /employees is for the owner and the manager.
    public let seesTeam: Bool

    public init(role: StaffRole, storeCount: Int) {
        seesCommissions = role == .owner || role == .manager || role == .accountant
        canTransfer = seesCommissions && storeCount > 1
        canLoad = seesCommissions
        canSetOpening = role == .owner
        seesTeam = role == .owner || role == .manager
    }
}

public enum YastasError {
    /// Sending the same form again is safe: each carries its own request id, and the opening balance and a confirmation
    /// count once.
    /// `conflict`: the 409 of an id already booked with other data. A new id would book the edited form as a second one.
    public static func text(_ error: Error, notFound: String? = nil, conflict: String? = nil) -> String {
        switch error as? NetworkError {
        case .httpError(statusCode: 409, _):
            conflict ?? "El primer intento sí se guardó, con otros datos. Cierra esta ventana y revísalo en la lista antes de registrar otro."
        case .httpError(statusCode: 404, _): notFound ?? "No se encontró. Actualiza la pantalla e intenta de nuevo."
        // Also how a connection lost halfway is reported.
        case .networkUnavailable, .timeout, .serverError, .noData, .decodingError, .unknown, nil:
            "No supimos si se guardó. Inténtalo otra vez desde aquí: no se registra dos veces."
        case let known?: known.errorDescription ?? "No se pudo guardar. Intenta de nuevo."
        }
    }

    /// The store has no opening balance yet.
    public static func isMissingWallet(_ error: Error) -> Bool {
        if case .httpError(statusCode: 404, _)? = error as? NetworkError { true } else { false }
    }
}
