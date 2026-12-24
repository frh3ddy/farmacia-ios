import Foundation

// MARK: - Stock Value Summary
//
// Inicio's "Valor del inventario · hoy" (board Inicio), at cost. Expired and expiring come from
// GET /inventory/aging/expiring?withinDays=90; the dashboard's own aging is time since receiving,
// not expiry. A lot can be in both an expiry row and "Más de 90 días en estante".

public struct StockValueSummary: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let label: String
        public let amount: String
        public let dot: Tone
    }

    public let total: String
    public let units: String
    public let rows: [Row]

    /// Nil without a value: the cashier's report has no costs. `lots`: nil when they didn't load.
    public init?(_ inventory: InventorySummary, lots: [ExpiringBatchInfo]?) {
        guard let value = StoreMonthResult.decimal(inventory.totalValue) else { return nil }
        total = StoreMonthResult.money(value)
        units = inventory.totalUnits == 1 ? "1 pieza en estante"
            : "\(inventory.totalUnits.formatted(.number.locale(Locale(identifier: "es_MX")))) piezas en estante"

        var rows: [Row] = []
        if let lots {
            func sum(expired: Bool) -> Decimal {
                lots.filter { $0.isExpired == expired }.reduce(0) { $0 + Decimal($1.cashValue ?? 0) }
            }
            let expired = sum(expired: true), soon = sum(expired: false)
            rows.append(Row(label: "Ya vencido", amount: StoreMonthResult.money(expired), dot: expired > 0 ? .critical : .neutral))
            rows.append(Row(label: "Vence en los próximos 90 días", amount: StoreMonthResult.money(soon), dot: soon > 0 ? .caution : .neutral))
        }
        if let old = StoreMonthResult.decimal(inventory.aging?.over90Days.value) {
            rows.append(Row(label: "Más de 90 días en estante", amount: StoreMonthResult.money(old), dot: .neutral))
        }
        self.rows = rows
    }
}
