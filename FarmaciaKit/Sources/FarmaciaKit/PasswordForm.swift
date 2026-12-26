import Foundation

// MARK: - Password Form
//
// The password that activates phones: changing my own (asks for the current one), the owner setting someone's,
// or getting back in with a recovery code.

public struct PasswordForm: Sendable {
    public enum Field: Hashable, Sendable { case email, code, current, new, repeated }
    public struct Problem: Equatable, Sendable {
        public let field: Field
        public let text: String
    }

    /// When the person has none (activation asks for it), or to recover the account.
    public let email: String?
    /// Only when recovering.
    public let code: String?
    /// Only when changing my own.
    public let current: String?
    public let new: String
    public let repeated: String

    public init(email: String? = nil, code: String? = nil, current: String? = nil, new: String, repeated: String) {
        // The server compares emails exactly.
        self.email = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.code = code?.trimmingCharacters(in: .whitespacesAndNewlines)
        (self.current, self.new, self.repeated) = (current, new, repeated)
    }

    /// The first thing to fix, top to bottom; nil when it can be sent.
    public var problem: Problem? {
        if let email, !ActivationForm.isEmail(email) { return Problem(field: .email, text: "Escribe un correo completo") }
        // Dashes, spaces and case don't matter: the server ignores them.
        if let code, code.count(where: { $0.isLetter || $0.isNumber }) != 16 { return Problem(field: .code, text: "El código lleva 16 letras y números") }
        if current?.isEmpty == true { return Problem(field: .current, text: "Escribe tu contraseña actual") }
        if new.count < 8 { return Problem(field: .new, text: "La contraseña nueva lleva al menos 8 caracteres") }
        if new == current { return Problem(field: .new, text: "La contraseña nueva es igual a la actual") }
        if repeated != new { return Problem(field: .repeated, text: "Las dos contraseñas nuevas no son iguales") }
        return nil
    }

    /// Changing my own didn't work, or may have: without an answer, trying again could call the current one wrong.
    public static func changeFailure(_ error: NetworkError) -> String {
        guard NetworkError.mayHaveCommitted(error) else { return error.errorDescription ?? "No se pudo cambiar la contraseña" }
        return "No hubo respuesta y puede que sí se haya guardado. Intenta otra vez: si la actual ya no sirve, ya cambió a la nueva."
    }

    /// Each code works once: after a lost answer, trying it again could call a good one wrong.
    public static func recoveryFailure(_ error: NetworkError) -> String {
        guard NetworkError.mayHaveCommitted(error) else { return error.errorDescription ?? "No se pudo guardar la contraseña" }
        return "No hubo respuesta y puede que sí se haya guardado. Intenta activar con la contraseña nueva; si no sirve, repite con el mismo código."
    }

    /// Codes are made on the web, where they can be printed.
    public static func codesLeft(_ count: Int) -> String {
        let make = "Créalos en la web, debajo de tu nombre."
        switch count {
        case ...0: return "No tienes. \(make)"
        case 1: return "Te queda 1. \(make)"
        case 2...3: return "Te quedan \(count). \(make)"
        default: return "Te quedan \(count)"
        }
    }

    /// A password is only used to activate phones, which an owner or encargado does.
    public static func isUseful(roles: [StaffRole]) -> Bool { roles.contains { $0 == .owner || $0 == .manager } }
}
