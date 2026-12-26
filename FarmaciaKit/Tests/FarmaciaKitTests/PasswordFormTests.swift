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

    @Test("Recovering asks for the email and one of the 16-character codes, however it was copied")
    func recovering() {
        func form(_ code: String, email: String = "Ana@Correo.com") -> PasswordForm {
            .init(email: email, code: code, new: "nuevaclave", repeated: "nuevaclave")
        }
        #expect(field(form("ABCD-EFGH-JKMN-PQRS")) == nil)
        #expect(field(form(" abcd efgh jkmn pqrs ")) == nil)
        #expect(field(form("ABCD-EFGH-JKMN")) == .code)
        #expect(field(form("")) == .code)
        #expect(field(form("", email: "ana")) == .email)
    }

    @Test("After a lost answer the code may be spent, so it says to try the new password first")
    func failedRecovery() throws {
        #expect(PasswordForm.recoveryFailure(.timeout).contains("activar"))
        let refused = try #require(NetworkError.from(statusCode: 400, body: Data(#"{"code":"RECOVERY_CODE_INVALID","message":"El correo o el código no son correctos"}"#.utf8)))
        #expect(PasswordForm.recoveryFailure(refused) == "El correo o el código no son correctos")
    }

    @Test("Ajustes says how many codes are left, and where to make them when few are")
    func codesLeft() {
        #expect(PasswordForm.codesLeft(10) == "Te quedan 10")
        #expect(PasswordForm.codesLeft(1).hasPrefix("Te queda 1. "))
        #expect(PasswordForm.codesLeft(0).hasPrefix("No tienes. "))
        #expect(PasswordForm.codesLeft(0).contains("web"))
    }
}
