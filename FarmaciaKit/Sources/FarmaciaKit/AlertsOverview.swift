import Foundation

// MARK: - Alertas' root
//
// The board's "Por atender" rows. A section that couldn't load says so: an empty
// screen would read as "Todo en orden".

/// One section's data. Each section loads on its own, so one can fail while the rest show.
public enum AlertLoad<Value: Sendable>: Sendable {
    case loading
    case loaded(Value)
    case failed

    public var value: Value? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    public var hasFailed: Bool {
        if case .failed = self { return true }
        return false
    }

    /// The state after a failed load: unchanged if it was only cancelled.
    public func after(failure error: Error) -> AlertLoad {
        NetworkError.isCancellation(error) ? self : .failed
    }
}

extension AlertLoad: Equatable where Value: Equatable {}

public enum AlertsOverview {
    /// The lists pushed from the root.
    public enum List: Hashable, Sendable {
        case missing, order, expiry, lowMargin, stalled, paused, suggestions

        public var title: String {
            switch self {
            case .missing: "Faltan"
            case .order: "Por pedir"
            case .expiry: "Vencidos y por vencer"
            case .lowMargin: "Margen bajo"
            case .stalled: "Dinero detenido"
            case .paused: "Pausados"
            case .suggestions: "Sugerencias para pausar"
            }
        }
    }

    public struct Row: Identifiable, Equatable, Sendable {
        public let list: List
        public let detail: String
        /// Nil when it couldn't load: a 0 would be a lie.
        public let figure: String?
        public let tone: Tone

        public var id: List { list }
        public var opens: Bool { figure != nil }
    }

    public static let failureText = "No se pudo cargar. Desliza hacia abajo para reintentar."

    /// `ordersStock` (owner, manager): Por pedir takes the place of Faltan.
    /// Rows at 0 are left out, and so is a section still loading.
    public static func rows(counts: AlertLoad<ProductCountsResponse>, expiry: AlertLoad<ExpiryAlerts>, canViewCosts: Bool, ordersStock: Bool = false) -> [Row] {
        let missing: List = ordersStock ? .order : .missing
        var rows: [Row] = []
        func failed(_ list: List) -> Row { Row(list: list, detail: failureText, figure: nil, tone: .neutral) }

        if let counts = counts.value {
            let out = AlertList.out.count(counts) ?? 0, low = AlertList.low.count(counts) ?? 0
            if out + low > 0 {
                let detail = [out > 0 ? "\(out) sin stock" : nil, low > 0 ? "\(low) con poco" : nil].compactMap { $0 }
                rows.append(Row(list: missing, detail: detail.joined(separator: " · "), figure: "\(out + low)", tone: .critical))
            }
        } else if counts.hasFailed {
            rows.append(failed(missing))
        }

        if let expiry = expiry.value {
            if expiry.productCount > 0 {
                rows.append(Row(list: .expiry, detail: expiry.summary, figure: "\(expiry.productCount)", tone: .critical))
            }
        } else if expiry.hasFailed {
            rows.append(failed(.expiry))
        }

        if canViewCosts {
            if let margin = counts.value?.lowMargin, margin > 0 {
                rows.append(Row(list: .lowMargin, detail: "Ganan menos de lo que pide la sucursal", figure: "\(margin)", tone: .caution))
            } else if counts.hasFailed {
                rows.append(failed(.lowMargin))
            }
        }
        return rows
    }

    /// "Todo en orden" only when every section this person sees loaded, and loaded empty.
    public static func isAllClear(counts: AlertLoad<ProductCountsResponse>, expiry: AlertLoad<ExpiryAlerts>,
                                  stalled: AlertLoad<StalledMoney>, canViewCosts: Bool) -> Bool {
        guard counts.value != nil, expiry.value != nil else { return false }
        if canViewCosts {
            guard let stalled = stalled.value, stalled.items.isEmpty else { return false }
        }
        return rows(counts: counts, expiry: expiry, canViewCosts: canViewCosts).isEmpty
    }
}
