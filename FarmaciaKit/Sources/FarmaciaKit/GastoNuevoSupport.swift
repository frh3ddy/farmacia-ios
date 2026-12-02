import Foundation

// MARK: - Nuevo gasto support (S22 step 8)
//
// The small decisions the sheet still needs: which weeks payroll can pick (C6),
// how a payroll-summary response becomes PayrollEntry's input, the reminder menu
// (D4, D6), and the toast after saving.

public enum PayrollWeeks {
    /// The last `count` closed weeks (lunes to domingo), newest first. A week closes when its Sunday is past.
    public static func closed(today: StoreDay, count: Int = 8) -> [ClosedRange<StoreDay>] {
        // weekday: 0 = domingo. Days back to this week's Monday.
        let sinceMonday = (today.weekday + 6) % 7
        let thisMonday = today.adding(days: -sinceMonday)
        return (1...max(count, 1)).map { back in
            let monday = thisMonday.adding(days: -7 * back)
            return monday...monday.adding(days: 6)
        }
    }
}

extension PayrollSummaryRecord {
    /// Hours at a Square location that isn't one of ours (no id) stay in the total, under this label.
    public static let unknownStoreName = "otra ubicación de Square"

    public func input(name: String) -> PayrollSummaryInput {
        PayrollSummaryInput(
            teamMemberId: teamMemberId, name: name, hourlyRate: hourlyRate > 0 ? hourlyRate : nil,
            stores: stores.map {
                .init(locationId: $0.locationId ?? "", locationName: $0.locationName ?? Self.unknownStoreName,
                      workedMinutes: $0.workedMinutes, cost: $0.cost)
            })
    }
}

public enum ReminderOption {
    /// "Recordarme" and "Aviso": Sin aviso, El mismo día, 1, 3, 7 días antes.
    public static let all: [Int?] = [nil, 0, 1, 3, 7]

    public static func label(_ days: Int?) -> String {
        switch days {
        case nil: "Sin aviso"
        case 0: "El mismo día, 9:00 a.m."
        case 1: "1 día antes, 9:00 a.m."
        case let n?: "\(n) días antes, 9:00 a.m."
        }
    }

    /// 9:00 Mexico City on the day `daysBefore` the due day. nil for Sin aviso.
    public static func fireDate(due: StoreDay, daysBefore: Int?) -> Date? {
        guard let daysBefore else { return nil }
        let day = due.adding(days: -daysBefore)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 9))
    }
}

/// No 409 in Nuevo gasto means "saved": every route replays an identical request with 200.
public enum GastoNuevoSave {
    /// The save error to show instead of the server's, or nil to use the usual one. Payroll 409s are already Spanish
    /// (who was paid, where). A plain POST /expenses 409 is the same clientRequestId with another amount, type or
    /// store (a save that went through, then the form changed): its server text is English and the old data stands.
    /// A payroll 403 (a store the payer can't book: another store's fixed salary) maps to `.unauthorized`; this line is more useful than the
    /// server's, so it wins.
    public static func message(for error: NetworkError, payroll: Bool) -> String? {
        if payroll, case .unauthorized = error {
            return "No tienes acceso a la sucursal donde se registra este pago. Pídele al dueño que lo registre."
        }
        // Codes before text: the reused request id on a pay route keeps its payment; on POST /expenses, its gasto.
        if payroll { return PayError.reused(error) }
        guard error.isConflict || PayError.reused(error) != nil else { return nil }
        return "Ya se guardó un gasto con otros datos (monto, tipo o sucursal). Revísalo en Gastos antes de guardar otra vez."
    }

    /// Se repite, after the rule was made: a reused request id saved earlier (the old data stands), so say that
    /// instead of "el pago no se registró". nil for any other error.
    public static func repeating(_ error: NetworkError, step: RepeatPlan.Step) -> String? {
        let text: String? = switch step {
        case .createRule: nil
        case .payOccurrence: PayError.reused(error)
        case .createExpense: message(for: error, payroll: false)
        }
        return text.map { "Se agregó a Recurrentes. " + $0 }
    }
}

public enum GastoNuevoToast {
    public static func text(type: ExpenseCategory, amount: Decimal, general: Bool, storeName: String, queued: Bool) -> String {
        if queued { return "Se envía cuando vuelva la señal" }
        let label = ExpenseDraft.chips.first { $0.type == type }?.label ?? type.title
        return "Gasto guardado: \(label) · \(ExpenseFormat.money(amount)) · \(general ? "general" : storeName)"
    }

    /// Payroll names where the server booked it (a fixed salary at its home store, hours split by store),
    /// not the session store. Nil when nothing came back.
    public static func payroll(booked: [ExpenseRecord], storeNames: [String: String]) -> String? {
        var order: [String?] = []
        var sums: [String?: Decimal] = [:]
        for row in booked {
            if sums[row.locationId] == nil { order.append(row.locationId) }
            sums[row.locationId, default: 0] += row.amount
        }
        func name(_ id: String?) -> String { id.map { storeNames[$0] ?? "otra sucursal" } ?? "general" }
        guard let only = order.first else { return nil }
        if order.count == 1 {
            return text(type: .payroll, amount: sums[only] ?? 0, general: only == nil, storeName: name(only), queued: false)
        }
        let parts = order.map { "\(ExpenseFormat.money(sums[$0] ?? 0)) en \(name($0))" }
        return "Gasto guardado: Nómina · " + parts.dropLast().joined(separator: ", ") + " y " + parts[parts.count - 1]
    }

    /// Se repite: the rule was created, then the payment's POST /expenses went to the offline queue.
    public static let queuedAfterRule = "Se agregó a Recurrentes. El pago se envía cuando vuelva la señal"
}
