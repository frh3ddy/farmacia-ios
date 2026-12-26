import Foundation

// MARK: - Sign-in Failure
//
// What to say when activating a phone or entering a PIN fails: what happened, and who fixes it.

public struct SignInFailure: Equatable, Sendable {
    public let title: String
    public let text: String
    /// Nothing was refused: the phone couldn't ask.
    public var isConnection = false

    public static func activation(_ error: NetworkError) -> SignInFailure {
        switch error {
        case .refused(let refusal) where refusal.code == AuthErrorCode.employeeInactive.rawValue:
            SignInFailure(title: "Esta cuenta está desactivada", text: "Pídele al dueño que te reactive en Empleados.")
        case .refused(let refusal) where refusal.code == AuthErrorCode.activationNotAllowed.rawValue:
            SignInFailure(title: "Esta cuenta no está lista", text: "Pídele al dueño que te ponga una contraseña.")
        // The only plain refusal here is the role's.
        case .unauthorized:
            SignInFailure(title: "Esta cuenta no activa teléfonos", text: "Solo el dueño o un encargado puede activar un teléfono nuevo.")
        case .accountLocked:
            SignInFailure(title: "Demasiados intentos", text: "Espera 15 minutos antes de volver a intentarlo.")
        case .networkUnavailable, .timeout:
            SignInFailure(title: "Sin conexión", text: "No se puede activar sin internet. Conéctate e intenta otra vez.", isConnection: true)
        default:
            SignInFailure(title: error.errorDescription ?? "No se pudo activar", text: "")
        }
    }

    public static func pin(_ error: NetworkError, timeZone: TimeZone = .current) -> SignInFailure {
        switch error {
        case .accountLocked(let until):
            SignInFailure(title: "Demasiados intentos", text: (until.map { "Intenta otra vez a las \(DisplayDate.time($0, timeZone: timeZone))" } ?? "Intenta más tarde")
                          + ", o pídele al dueño que lo desbloquee en Ajustes › Dispositivos.")
        case .networkUnavailable, .timeout:
            SignInFailure(title: "Sin conexión", text: "No se puede comprobar tu PIN sin internet.", isConnection: true)
        default:
            SignInFailure(title: error.errorDescription ?? "No se pudo entrar", text: "")
        }
    }
}
