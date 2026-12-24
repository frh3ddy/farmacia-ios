import Foundation

/// Where the scanner was opened from. The mode is fixed by it (Escanear board, decided 2026-11-21): there is no
/// mode switch on screen.
public enum ScanEntry: String, Identifiable, Sendable {
    /// Productos › scan: look a product up.
    case productos
    /// Inventario › Recibir: a run of receivings.
    case recibir
    /// Conteo general: a run of counts.
    case conteo

    public var id: String { rawValue }

    /// A cashier only consults, whatever opened the scanner (the API refuses receiving and counting).
    public func mode(canManageInventory: Bool) -> ScanMode {
        guard canManageInventory else { return .consult }
        switch self {
        case .productos: return .consult
        case .recibir: return .receive
        case .conteo: return .count
        }
    }
}

/// What the run needs before the camera can scan.
public enum ScanSetup {
    /// Recibir asks "¿De quién recibes?" on the camera first; "Sin proveedor" is a choice too.
    public static func needsSupplier(mode: ScanMode, supplierChosen: Bool) -> Bool {
        mode == .receive && !supplierChosen
    }

    /// A read counts only when the run is set up and the search isn't in use: with the keyboard up a
    /// barcode that drifts into view would open a product mid-typing.
    public static func cameraRuns(mode: ScanMode, supplierChosen: Bool, isSearching: Bool) -> Bool {
        !needsSupplier(mode: mode, supplierChosen: supplierChosen) && !isSearching
    }
}

/// The one sheet under the camera, and how tall it is for what it shows.
public enum ScanSheetView: Equatable, Sendable {
    case idle, product, unknownCode, searching, summary

    public enum Detent: Equatable, Sendable { case small, medium, large }

    public var detent: Detent {
        switch self {
        case .idle: .small
        case .product, .unknownCode: .medium
        case .searching, .summary: .large
        }
    }

    /// The summary and the search win over a product; a product over the idle search line.
    public static func current(isSearching: Bool, hasProduct: Bool, unknownCode: Bool, showsSummary: Bool) -> ScanSheetView {
        if showsSummary { return .summary }
        if isSearching { return .searching }
        if unknownCode { return .unknownCode }
        return hasProduct ? .product : .idle
    }
}
