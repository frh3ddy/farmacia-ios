import Foundation

// MARK: - Unknown Code
//
// What the scanner says about a code it can't open (board Escanear, "unknown"): only who can add products gets
// Dar de alta. Without an answer from the server it doesn't say the code is new.

public struct UnknownCode: Equatable, Sendable {
    /// As printed on the box, to show or type.
    public let code: String
    /// The server answered; false: no connection, so the product may exist.
    let wasChecked: Bool
    let mode: ScanMode
    public let offersCreate: Bool

    public init(code: String, wasChecked: Bool, canCreate: Bool, mode: ScanMode) {
        self.code = BarcodeLookup.newProductBarcode(code)
        self.wasChecked = wasChecked
        self.mode = mode
        offersCreate = canCreate
    }

    public var title: String {
        wasChecked ? "Este código no está en el catálogo" : "No se pudo buscar este código"
    }

    public var hint: String {
        guard wasChecked else {
            return "Revisa tu conexión y escanéalo otra vez." + (offersCreate ? " Dalo de alta solo si sabes que es nuevo." : "")
        }
        guard offersCreate else { return "Pídele al encargado que lo dé de alta. Muéstrale este código." }
        // Consultar opens the new product instead of coming back.
        return "Dalo de alta: el código ya va capturado." + (mode == .consult ? "" : " Después vuelves aquí para seguir escaneando.")
    }
}
