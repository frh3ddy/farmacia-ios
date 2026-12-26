import Foundation

// MARK: - Password Form
//
// The password that activates phones: changing my own (asks for the current one), or the owner setting someone's.

public struct PasswordForm: Sendable {
    public enum Field: Hashable, Sendable { case email, current, new, repeated }
    public struct Problem: Equatable, Sendable {
        public let field: Field
        public let text: String
    }

    /// Only when the person has none: activation asks for it.
    public let email: String?
    /// Only when changing my own.
    public let current: String?
    public let new: String
    public let repeated: String

    public init(email: String? = nil, current: String? = nil, new: String, repeated: String) {
        // The server compares emails exactly.
        self.email = email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        (self.current, self.new, self.repeated) = (current, new, repeated)
    }

    /// The first thing to fix, top to bottom; nil when it can be sent.
    public var problem: Problem? {
        if let email, !ActivationForm.isEmail(email) { return Problem(field: .email, text: "Escribe un correo completo") }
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

    /// A password is only used to activate phones, which an owner or encargado does.
    public static func isUseful(roles: [StaffRole]) -> Bool { roles.contains { $0 == .owner || $0 == .manager } }
}
