import Foundation
import Testing
@testable import FarmaciaKit

struct StaffRoleTests {
    struct Box: Decodable { let role: StaffRole }

    @Test("given a role from the server, should decode it",
          arguments: [("OWNER", StaffRole.owner), ("MANAGER", .manager), ("CASHIER", .cashier), ("ACCOUNTANT", .accountant)])
    func decodes(raw: String, role: StaffRole) throws {
        let box = try JSONDecoder().decode(Box.self, from: Data(#"{"role":"\#(raw)"}"#.utf8))
        #expect(box.role == role)
    }

    @Test("given AUDITOR, a role the app doesn't know, should decode .unknown instead of failing")
    func unknownRole() throws {
        let box = try JSONDecoder().decode(Box.self, from: Data(#"{"role":"AUDITOR"}"#.utf8))
        #expect(box.role == .unknown)
    }

    @Test("given a known role, should encode the server's raw value")
    func encodes() throws {
        struct Out: Encodable { let role: StaffRole }
        let json = try JSONEncoder().encode(Out(role: .manager))
        #expect(String(decoding: json, as: UTF8.self) == #"{"role":"MANAGER"}"#)
    }

    @Test("given each role, displayName should be Dueño, Encargado, Cajero, Contador (D5)",
          arguments: [(StaffRole.owner, "Dueño"), (.manager, "Encargado"), (.cashier, "Cajero"), (.accountant, "Contador")])
    func displayName(role: StaffRole, name: String) {
        #expect(role.displayName == name)
    }

    @Test("given the roles an owner can assign, should be the four known ones without .unknown")
    func assignable() {
        #expect(StaffRole.allCases == [.owner, .manager, .cashier, .accountant])
    }
}
