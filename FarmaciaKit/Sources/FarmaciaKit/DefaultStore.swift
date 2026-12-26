// MARK: - Default Store
//
// "Sucursal al entrar": the store a person's session opens with on this phone. The server always starts in the
// phone's own store, so the app switches right after the PIN. Choices are kept per person, employee id to store id.

public enum DefaultStore {
    /// The store to switch to after the PIN; nil stays where the server started.
    public static func toOpen(saved: String?, accessible: [String], current: String?) -> String? {
        guard let saved, saved != current, accessible.contains(saved) else { return nil }
        return saved
    }

    /// When the switch fails: a clear refusal leaves the session in the phone's store. After a lost answer the server may be
    /// in the other one, and an ended session or revoked phone can't go on, so the sign-in has to fail.
    public static func staysInPhoneStore(after error: NetworkError) -> Bool {
        switch error {
        case .sessionExpired, .deviceNotActivated: false
        case .refused(let refusal) where refusal.code == AuthErrorCode.employeeInactive.rawValue: false
        default: !NetworkError.mayHaveCommitted(error)
        }
    }

    /// Nil goes back to the phone's own store.
    public static func choosing(_ storeId: String?, for employeeId: String, in choices: [String: String]) -> [String: String] {
        var choices = choices
        choices[employeeId] = storeId
        return choices
    }
}
