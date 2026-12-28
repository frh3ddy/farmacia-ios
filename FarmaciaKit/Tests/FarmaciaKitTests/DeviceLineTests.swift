import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Device line")
struct DeviceLineTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("says what kind of device it is, in Spanish", arguments: [
        ("MOBILE", "Teléfono"), ("WEB", "Navegador"), ("FIXED", "Fijo"), ("KIOSK", "Dispositivo")
    ])
    func kind(type: String, text: String) {
        #expect(DeviceLine.text(type: type, lastActiveAt: nil, now: now) == "\(text) · sin actividad registrada")
    }

    @Test("says when it was last used", arguments: [
        (20.0, "hace un momento"), (600.0, "hace 10 min"), (7_200.0, "hace 2 h"), (86_400.0 * 20, "hace 20 días")
    ])
    func lastUse(seconds: Double, text: String) {
        #expect(DeviceLine.text(type: "MOBILE", lastActiveAt: now.addingTimeInterval(-seconds), now: now) == "Teléfono · \(text)")
    }

    @Test("the confirmation says when it is the phone in use; an older server doesn't say", arguments: [
        (true, "Es el teléfono que estás usando: sale de Farmacia ahora mismo. Para volver a usarlo se necesita la clave del dueño o del encargado."),
        (false, "«Mostrador» sale de Farmacia. Para volver a usarlo se necesita la clave del dueño o del encargado."),
        (nil, "«Mostrador» sale de Farmacia. Para volver a usarlo se necesita la clave del dueño o del encargado. Si es el que estás usando, se cierra aquí mismo.")
    ] as [(Bool?, String)])
    func warning(isCurrent: Bool?, text: String) {
        #expect(DeviceLine.deactivateWarning(name: "Mostrador", isCurrent: isCurrent) == text)
    }
}
