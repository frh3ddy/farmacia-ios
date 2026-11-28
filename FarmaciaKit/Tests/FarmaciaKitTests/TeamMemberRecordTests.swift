import Foundation
import Testing
@testable import FarmaciaKit

// Shape: ops labor.controller.ts listTeamMembers -> { success, count, data: TeamMemberSummary[] }
struct TeamMemberRecordTests {
    let json = """
    {"success":true,"count":2,"data":[
     {"id":"tm1","givenName":"Jaquelín","familyName":"Pérez","fullName":"Jaquelín Pérez","status":"ACTIVE",
      "locations":[{"locationId":"l1","locationName":"Oriente"},{"locationId":"l2","locationName":"Farmacia Lolita"}]},
     {"id":"tm2","givenName":"Luis","familyName":"","fullName":"Luis","status":null,"locations":[]}]}
    """

    @Test("given the team-members envelope, should decode names and each member's stores")
    func decodes() throws {
        let r = try JSONDecoder().decode(TeamMembersEnvelope.self, from: Data(json.utf8))
        #expect(r.data.count == 2)
        #expect(r.data[0].fullName == "Jaquelín Pérez")
        #expect(r.data[0].locations.map(\.locationId) == ["l1", "l2"])
        #expect(r.data[0].locations[1].locationName == "Farmacia Lolita")
        #expect(r.data[1].status == nil)
        #expect(r.data[1].locations.isEmpty)
    }

    @Test("given a member, should know whether they work at a store")
    func worksAt() throws {
        let r = try JSONDecoder().decode(TeamMembersEnvelope.self, from: Data(json.utf8))
        #expect(r.data[0].works(at: "l2"))
        #expect(!r.data[1].works(at: "l1"))
    }
}
