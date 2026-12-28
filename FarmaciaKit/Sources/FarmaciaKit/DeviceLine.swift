import Foundation

/// What Dispositivos says under a device's name: "Teléfono · hace 2 h".
public enum DeviceLine {
    public static func text(type: String, lastActiveAt: Date?, now: Date) -> String {
        "\(kind(type)) · \(lastActiveAt.map { CatalogSyncStatus.age(now.timeIntervalSince($0)) } ?? "sin actividad registrada")"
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
