import Foundation

/// What Dispositivos says under a device's name: "Teléfono · hace 2 h".
public enum DeviceLine {
    public static func text(type: String, lastActiveAt: Date?, now: Date) -> String {
        "\(kind(type)) · \(lastActiveAt.map { CatalogSyncStatus.age(now.timeIntervalSince($0)) } ?? "sin actividad registrada")"
    }

    /// `isCurrent` nil: an older server that doesn't say which device is asking.
    public static func deactivateWarning(name: String, isCurrent: Bool?) -> String {
        let back = "Para volver a usarlo se necesita la clave del dueño o del encargado."
        switch isCurrent {
        case true?: return "Es el teléfono que estás usando: sale de Farmacia ahora mismo. \(back)"
        case false?: return "«\(name)» sale de Farmacia. \(back)"
        case nil: return "«\(name)» sale de Farmacia. \(back) Si es el que estás usando, se cierra aquí mismo."
        }
    }

    private static func kind(_ type: String) -> String {
        switch type {
        case "MOBILE": "Teléfono"
        case "WEB": "Navegador"
        case "FIXED": "Fijo"
        default: "Dispositivo"
        }
    }
}
