import Foundation

/// The store's Movimientos (board `MovTienda`): receivings and transfers made together are one row, by day.
public enum StoreMovements {
    /// One receiving or adjustment, as the API lists them.
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: String
        public let productId: String
        public let productName: String
        public let kind: Movement.Kind
        public let quantity: Int
        public let date: Date
        public let supplier: String?
        public let person: String?
        public let note: String?
        /// The store a transfer went to.
        public let destination: String?
        public let unitCost: String?
        public let totalCost: String?
        public let squareFailed: Bool

        public init(id: String, productId: String, productName: String, kind: Movement.Kind, quantity: Int, date: Date, supplier: String? = nil,
                    person: String? = nil, note: String? = nil, destination: String? = nil, unitCost: String? = nil, totalCost: String? = nil, squareFailed: Bool = false) {
            self.id = id
            self.productId = productId
            self.productName = productName
            self.kind = kind
            self.quantity = quantity
            self.date = date
            self.supplier = supplier
            self.person = person
            self.note = note
            self.destination = destination
            self.unitCost = unitCost
            self.totalCost = totalCost
            self.squareFailed = squareFailed
        }

        /// "12 uds × $27.40 · 10:12 a.m.", inside an open row.
        public func detail(timeZone: TimeZone = .current) -> String {
            let units = "\(abs(quantity)) \(abs(quantity) == 1 ? "ud" : "uds")"
            let cost = kind == .receiving ? unitCost.map { " × \(ReportFormat.currency($0))" } : nil
            return "\(units)\(cost ?? "") · \(DisplayDate.time(date, timeZone: timeZone))"
        }
    }

    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case all = "Todo", receivings = "Recepciones", losses = "Mermas", adjustments = "Ajustes", counts = "Conteos", transfers = "Traspasos"
        public var id: String { rawValue }

        init(_ kind: Movement.Kind) {
            switch kind {
            case .receiving: self = .receivings
            case .adjustment(let type):
                switch type {
                case .expired, .damage, .theft, .writeOff, .transitLoss: self = .losses
                case .countCorrection, .openingCount: self = .counts
                case .transferIn, .transferOut: self = .transfers
                default: self = .adjustments
                }
            }
        }
    }

    public enum Period: String, CaseIterable, Identifiable, Sendable {
        case today = "Hoy", week = "7 días", month = "30 días"
        public var id: String { rawValue }
        var daysBack: Int { self == .today ? 0 : self == .week ? 6 : 29 }

        /// Its first moment: today counts as one of the days.
        public func start(now: Date = Date(), timeZone: TimeZone = .current) -> Date {
            let calendar = StoreMovements.calendar(timeZone)
            return calendar.date(byAdding: .day, value: -daysBack, to: calendar.startOfDay(for: now)) ?? now
        }

        /// The shortest one that reaches `day` (yyyy-MM-dd); nil when it's further back than any.
        public static func reaching(_ day: String, now: Date = Date(), timeZone: TimeZone = .current) -> Period? {
            guard let date = LocalDay.date(from: day, timeZone: timeZone) else { return nil }
            return allCases.first { $0.start(now: now, timeZone: timeZone) <= date }
        }
    }

    public struct Row: Identifiable, Equatable, Sendable {
        /// Oldest first.
        public let entries: [Entry]
        public var id: String { entries[0].id }
        public var kind: Kind { Kind(entries[0].kind) }
        public var quantity: Int { entries.reduce(0) { $0 + $1.quantity } }
        public var isGroup: Bool { entries.count > 1 }
        public var failedCount: Int { entries.count(where: \.squareFailed) }

        public var title: String {
            let first = entries[0]
            switch first.kind {
            case .receiving: return first.supplier.map { "Recepción · \($0)" } ?? "Recepción"
            case .adjustment(.transferOut): return first.destination.map { "Traspaso a \($0)" } ?? AdjustmentType.transferOut.movementTitle
            case .adjustment(let type): return type.movementTitle
            }
        }

        /// The product or how many, and what it cost: receivings and what was lost.
        public var subtitle: String {
            // One product from two lots is two entries.
            let products = Set(entries.map(\.productId)).count
            let what = products > 1 ? "\(products) productos" : entries[0].productName
            guard kind == .receivings || (kind != .transfers && quantity < 0) else { return what }
            let costs = entries.compactMap { $0.totalCost.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } }
            guard costs.count == entries.count, let total = Optional(costs.reduce(0, +)), total != 0 else { return what }
            return "\(what) · \(ReportFormat.currency("\(abs(total))")) a costo"
        }

        /// "Dolores · 10:12 – 10:40 a.m."
        public func meta(timeZone: TimeZone = .current) -> String {
            let first = entries[0], start = DisplayDate.time(first.date, timeZone: timeZone)
            let end = DisplayDate.time(entries[entries.count - 1].date, timeZone: timeZone)
            let time = start == end ? start : "\(start.suffix(4) == end.suffix(4) ? String(start.dropLast(5)) : start) – \(end)"
            return [first.person, time, first.destination == nil ? first.note : nil].compactMap { $0 }.joined(separator: " · ")
        }

        public var squareTag: String? { failedCount > 0 ? "\(failedCount) sin enviar a Square" : nil }
    }

    public struct Day: Identifiable, Equatable, Sendable {
        public let title: String
        /// "+37 · −2"
        public let sum: String
        public let rows: [Row]
        public var id: String { title }
    }

    /// Newest first. Receivings by the same person from the same supplier, or a transfer's products, are one row
    /// while there are less than 30 minutes since the last one, within a day.
    public static func rows(_ entries: [Entry], timeZone: TimeZone = .current) -> [Row] {
        struct Key: Hashable { let isReceiving: Bool, isOut: Bool, person: String?, source: String? }
        let calendar = calendar(timeZone)
        var groups: [[Entry]] = [], open: [Key: Int] = [:]
        for entry in entries.sorted(by: { ($0.date, $0.id) < ($1.date, $1.id) }) {
            let kind = Kind(entry.kind)
            guard kind == .receivings || kind == .transfers else {
                groups.append([entry])
                continue
            }
            let key = Key(isReceiving: kind == .receivings, isOut: entry.quantity < 0, person: entry.person, source: kind == .receivings ? entry.supplier : entry.note)
            if let index = open[key], let last = groups[index].last,
               entry.date.timeIntervalSince(last.date) < 30 * 60, calendar.isDate(entry.date, inSameDayAs: last.date) {
                groups[index].append(entry)
            } else {
                open[key] = groups.count
                groups.append([entry])
            }
        }
        return groups.map(Row.init(entries:)).sorted { $0.entries[0].date > $1.entries[0].date }
    }

    public static func search(_ rows: [Row], _ text: String) -> [Row] {
        func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let words = fold(text).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return rows }
        return rows.filter { row in
            let hay = fold(([row.title] + row.entries.flatMap { [$0.productName, $0.supplier, $0.person, $0.note].compactMap { $0 } }).joined(separator: " "))
            return words.allSatisfy { hay.contains($0) }
        }
    }

    public static func days(_ rows: [Row], now: Date = Date(), timeZone: TimeZone = .current) -> [Day] {
        let calendar = calendar(timeZone)
        return Dictionary(grouping: rows) { calendar.startOfDay(for: $0.entries[0].date) }
            .sorted { $0.key > $1.key }
            .map { day, rows in
                let name = DisplayDate.weekday(day, timeZone: timeZone)
                let back = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: now)).day
                let title = back == 0 ? "Hoy · \(name)" : back == 1 ? "Ayer · \(name)" : name.prefix(1).uppercased() + name.dropFirst()
                let added = rows.map(\.quantity).filter { $0 > 0 }.reduce(0, +), taken = rows.map(\.quantity).filter { $0 < 0 }.reduce(0, +)
                let sum = [added > 0 ? "+\(added)" : nil, taken < 0 ? "−\(-taken)" : nil].compactMap { $0 }.joined(separator: " · ")
                return Day(title: title, sum: sum, rows: rows)
            }
    }

    static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
