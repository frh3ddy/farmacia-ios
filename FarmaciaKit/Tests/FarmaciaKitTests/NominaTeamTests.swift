import Foundation
import Testing
@testable import FarmaciaKit

// S24 step 3 (D1, D9): the people chips and "En turno ahora".
struct NominaTeamTests {
    static let membersJSON = """
    {"data":[
     {"id":"jaq","fullName":"Jaquelín Perez Asencion","locations":[{"locationId":"ori","locationName":"Oriente"},{"locationId":"lol","locationName":"Farmacia Lolita"}]},
     {"id":"mar","fullName":"Maribel Santamaria","locations":[{"locationId":"ori","locationName":"Oriente"}]},
     {"id":"dol","fullName":"Maria Dolores Santamaria","locations":[{"locationId":"ori","locationName":"Oriente"}]},
     {"id":"noh","fullName":"Nohemi Chico","locations":[{"locationId":"ori","locationName":"Oriente"}]},
     {"id":"kar","fullName":"Karla Ruiz","locations":[{"locationId":"lol","locationName":"Farmacia Lolita"}]}]}
    """
    static var members: [TeamMemberRecord] {
        try! JSONDecoder().decode(TeamMembersEnvelope.self, from: Data(membersJSON.utf8)).data
    }
    static let names = ["ori": "Oriente", "lol": "Farmacia Lolita"]
    static func at(_ text: String) -> Date { StoreClock.date(text)! }
    static let fetchedAt = at("2026-11-23T15:42:00-06:00")
    static let maribel = ActiveShiftRecord(teamMemberId: "mar", name: "Maribel Santamaria", locationId: "ori",
                                           startAt: at("2026-11-23T14:55:00-06:00"))

    @Test("given a store scope at Oriente and 5 members (one only at Lolita), should show 4 chips")
    func storeChips() {
        let team = NominaTeam.make(members: Self.members, active: [], scope: .store("ori"), storeNames: Self.names,
                                   fetchedAt: Self.fetchedAt)
        #expect(team.chips.map(\.id) == ["dol", "jaq", "mar", "noh"])
    }

    @Test("given Karla live at Oriente but assigned only to Lolita, she should get a chip")
    func liveUnassigned() {
        let karla = ActiveShiftRecord(teamMemberId: "kar", name: "Karla Ruiz", locationId: "ori",
                                      startAt: Self.at("2026-11-23T09:00:00-06:00"))
        let team = NominaTeam.make(members: Self.members, active: [karla], scope: .store("ori"), storeNames: Self.names,
                                   fetchedAt: Self.fetchedAt)
        #expect(team.chips.first?.id == "kar")
        #expect(team.chips.first?.isLive == true)
        #expect(team.chips.count == 5)
    }

    @Test("given a live person missing from team-members, the chip should come from the active shift")
    func liveUnknown() {
        let ghost = ActiveShiftRecord(teamMemberId: "zz", name: nil, locationId: "ori", startAt: Self.fetchedAt)
        let team = NominaTeam.make(members: [], active: [ghost], scope: .store("ori"), storeNames: Self.names,
                                   fetchedAt: Self.fetchedAt)
        #expect(team.chips.map(\.short) == ["Sin nombre en Square"])
    }

    @Test("given owner Todas, should list every member")
    func all() {
        let team = NominaTeam.make(members: Self.members, active: [], scope: .all, storeNames: Self.names,
                                   fetchedAt: Self.fetchedAt)
        #expect(team.chips.count == 5)
    }

    @Test("given Maribel live since 2:55 p.m. fetched at 3:42 p.m., the row and caption, and live first in the chips")
    func liveRow() throws {
        let team = NominaTeam.make(members: Self.members, active: [Self.maribel], scope: .store("ori"),
                                   storeNames: Self.names, fetchedAt: Self.fetchedAt)
        let row = try #require(team.live.first)
        #expect(row.name == "Maribel Santamaria")
        #expect(row.detail == "en Oriente · desde 2:55 p.m.")
        #expect(row.duration == "0:47 h")
        #expect(team.asOf == "act. 3:42 p.m.")
        #expect(team.chips.first?.id == "mar")
        #expect(team.chips.first?.isLive == true)
    }

    @Test("given a store scope, someone live at the other store shouldn't be listed live")
    func liveElsewhere() {
        let lolita = ActiveShiftRecord(teamMemberId: "jaq", name: "Jaquelín", locationId: "lol", startAt: Self.fetchedAt)
        let team = NominaTeam.make(members: Self.members, active: [lolita], scope: .store("ori"), storeNames: Self.names,
                                   fetchedAt: Self.fetchedAt)
        #expect(team.live.isEmpty)
        #expect(team.chips.allSatisfy { !$0.isLive })
    }

    @Test("given Maria Dolores Santamaria, should read Dolores and DS")
    func names() {
        let team = NominaTeam.make(members: Self.members, active: [], scope: .store("ori"), storeNames: Self.names,
                                   fetchedAt: Self.fetchedAt)
        let dolores = team.chips.first { $0.id == "dol" }
        #expect(dolores?.short == "Dolores")
        #expect(dolores?.initials == "DS")
    }

    @Test("given each role, the scope: only the owner can pick Todas")
    func scopes() {
        #expect(NominaScope.make(role: .owner, storeId: "ori", wantsAll: true) == .all)
        #expect(NominaScope.make(role: .owner, storeId: "ori", wantsAll: false) == .store("ori"))
        #expect(NominaScope.make(role: .manager, storeId: "ori", wantsAll: true) == .store("ori"))
        #expect(NominaScope.make(role: .accountant, storeId: "ori", wantsAll: true) == .store("ori"))
    }
}
