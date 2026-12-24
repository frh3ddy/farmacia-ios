import Foundation

/// What a product row says in an Alertas list: why it's there, and the figure on the right.
public struct AlertProductLine: Equatable, Sendable {
    public var detail: String?
    public var figure: String?
    public var figureNote: String?
    public var tone: Tone = .neutral

    public init(list: AlertList, alert: StockAlert?, stock: Int, price: Double?, cost: Double?, now: Date = Date(), timeZone: TimeZone = .current) {
        switch list {
        case .out:
            detail = alert?.reasonText(quantity: stock)
            figure = "Agotado"
            figureNote = alert?.zeroSince.map { DisplayDate.relative($0, now: now, timeZone: timeZone) }
            tone = .critical
        case .low:
            detail = alert?.reasonText(quantity: stock)
            figure = stock == 1 ? "Queda 1" : "Quedan \(stock)"
            tone = .caution
        case .lowMargin:
            guard let price, let cost, let margin = PriceMargin(price: price, cost: cost) else { return }
            detail = "Precio \(ReportFormat.currency(price)) · costo \(ReportFormat.currency(cost))"
            figure = String(format: "%.1f%%", margin.percent)
            figureNote = "\(margin.perUnit < 0 ? "pierde" : "gana") \(ReportFormat.currency(abs(margin.perUnit)))"
            tone = margin.perUnit < 0 ? .critical : .caution
        case .paused:
            detail = alert?.pauseReason?.label
            figure = stock == 1 ? "1 ud" : "\(stock) uds"
        }
    }
}
