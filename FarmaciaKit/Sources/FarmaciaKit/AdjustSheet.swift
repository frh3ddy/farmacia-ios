import Foundation

// Ajustar inventario (docs/design/boards/Ajustar.dc.html): "¿Qué pasó?" picks a mode, the mode picks the reasons.

public enum AdjustMode: String, CaseIterable, Sendable {
    case sacar, agregar, contar

    public init(_ type: AdjustmentType) {
        switch type {
        case .countCorrection, .openingCount: self = .contar
        case .found, .returnType: self = .agregar
        default: self = .sacar
        }
    }

    public var title: String {
        switch self {
        case .sacar: "Sacar"
        case .agregar: "Agregar"
        case .contar: "Contar"
        }
    }

    public var subtitle: String {
        switch self {
        case .sacar: "merma o baja"
        case .agregar: "regresa o aparece"
        case .contar: "corregir conteo"
        }
    }

    public var reasons: [AdjustmentType] {
        switch self {
        case .sacar: [.expired, .damage, .theft, .other]
        case .agregar: [.returnType, .found]
        case .contar: []
        }
    }

    public var defaultType: AdjustmentType { reasons.first ?? .countCorrection }
}

/// Sacar and Agregar. Contar keeps `CountCorrection` / `CountSave`.
public enum AdjustSheet {
    public enum Submit: Equatable, Sendable {
        case blocked(String)
        case ready(String)
    }

    public struct FillChip: Equatable, Sendable {
        public let label: String
        public let quantity: Int
        public init(label: String, quantity: Int) {
            self.label = label
            self.quantity = quantity
        }
    }

    public static func label(_ reason: AdjustmentType) -> String {
        switch reason {
        case .expired: "Vencido"
        case .damage: "Dañado"
        case .theft: "Robo"
        case .returnType: "Devolución de cliente"
        case .found: "Encontrado"
        default: "Otro"
        }
    }

    public static func hint(_ reason: AdjustmentType) -> String {
        switch reason {
        case .expired: "Pérdida · sale primero lo que entró primero."
        case .damage: "Pérdida · roto, abierto o en mal estado."
        case .theft: "Pérdida · se suma al reporte de mermas."
        case .returnType: "Solo si se puede volver a vender. Si viene dañado, no lo agregues."
        case .found: "Producto que apareció en piso o bodega."
        default: "Escribe qué pasó en la nota."
        }
    }

    /// The API negates the fixed removal types itself; "Otro" is signed by the sender.
    public static func sentQuantity(_ reason: AdjustmentType, _ quantity: Int) -> Int {
        reason == .other ? -abs(quantity) : abs(quantity)
    }

    public static func submit(_ reason: AdjustmentType, quantity: Int, stock: Int?, note: String) -> Submit {
        guard quantity > 0 else { return .blocked("Indica la cantidad") }
        if AdjustMode(reason) == .sacar, let stock, quantity > stock {
            return .blocked("Solo hay \(units(max(0, stock)))")
        }
        if reason == .other, note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .blocked("Escribe qué pasó")
        }
        let verb = switch reason {
        case .expired: "Registrar vencido"
        case .damage: "Registrar daño"
        case .theft: "Registrar robo"
        case .returnType: "Agregar devolución"
        case .found: "Agregar encontrado"
        default: "Registrar baja"
        }
        return .ready("\(verb) · \(units(quantity))")
    }

    /// nil when there is nothing to fill, or the expired count isn't known.
    public static func fillChip(_ reason: AdjustmentType, stock: Int?, expired: Int?) -> FillChip? {
        guard AdjustMode(reason) == .sacar else { return nil }
        if reason == .expired {
            guard let expired, expired > 0 else { return nil }
            return FillChip(label: "Vencidas · \(expired)", quantity: expired)
        }
        guard let stock, stock > 0 else { return nil }
        return FillChip(label: "Todo · \(stock)", quantity: stock)
    }

    public static func expiredWarning(_ reason: AdjustmentType, quantity: Int, expired: Int?) -> String? {
        guard reason == .expired, let expired, quantity > expired else { return nil }
        return "Solo \(units(expired)) están vencidas. Las demás saldrían de un lote vigente."
    }

    public static func countWarning(change: Int, stock: Int) -> String? {
        let off = abs(change)
        guard off >= 3, stock > 0, Double(off) / Double(stock) >= 0.3 else { return nil }
        let percent = Int((Double(off) / Double(stock) * 100).rounded())
        return "Diferencia de \(units(off)) (\(percent)%). Vuelve a contar antes de guardar."
    }

    private static func units(_ count: Int) -> String { count == 1 ? "1 ud" : "\(count) uds" }
}
