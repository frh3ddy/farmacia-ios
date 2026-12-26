import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Password form")
struct PasswordFormTests {
    private func field(_ form: PasswordForm) -> PasswordForm.Field? { form.problem?.field }

    @Test("Changing my own: the current one first, then 8 characters, different, and typed twice the same")
    func own() {
        #expect(field(.init(current: "", new: "nuevaclave", repeated: "nuevaclave")) == .current)
        #expect(field(.init(current: "vieja123", new: "corta12", repeated: "corta12")) == .new)
        #expect(field(.init(current: "vieja123", new: "vieja123", repeated: "vieja123")) == .new)
        #expect(field(.init(current: "vieja123", new: "nuevaclave", repeated: "nuevaClave")) == .repeated)
        #expect(field(.init(current: "vieja123", new: "nuevaclave", repeated: "nuevaclave")) == nil)
    }

    @Test("Setting someone's: no current one; the email only when they have none")
    func someone() {
        #expect(field(.init(new: "nuevaclave", repeated: "nuevaclave")) == nil)
        #expect(field(.init(email: "ana", new: "nuevaclave", repeated: "nuevaclave")) == .email)
        let form = PasswordForm(email: " Ana@Correo.com ", new: "nuevaclave", repeated: "nuevaclave")
        #expect(form.problem == nil && form.email == "ana@correo.com")
    }

    @Test("Only an owner or encargado activates phones, in any of their stores")
    func whoNeedsOne() {
        #expect(PasswordForm.isUseful(roles: [.cashier, .manager]))
        #expect(PasswordForm.isUseful(roles: [.owner]))
        #expect(!PasswordForm.isUseful(roles: [.cashier, .accountant]))
        #expect(!PasswordForm.isUseful(roles: []))
    }

    @Test("After a lost answer my password may have changed, so it says how to tell; a refusal says why")
    func failedChange() throws {
        #expect(PasswordForm.changeFailure(.timeout).contains("ya no sirve"))
        let refused = try #require(NetworkError.from(statusCode: 400, body: Data(#"{"code":"CURRENT_PASSWORD_INVALID","message":"La contraseña actual no es correcta"}"#.utf8)))
        #expect(PasswordForm.changeFailure(refused) == refused.errorDescription)
        #expect(!PasswordForm.changeFailure(refused).contains("ya no sirve"))
    }
}
