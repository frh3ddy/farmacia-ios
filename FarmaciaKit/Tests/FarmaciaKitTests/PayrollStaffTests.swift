import Foundation
import Testing
@testable import FarmaciaKit

// S23 step 5 (D7): the payroll editor's "Por persona" rows, the estimate line and the PUT /expenses/payroll-config body.

private func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
    try! JSONDecoder().decode(type, from: Data(json.utf8))
}

private let members = decode([TeamMemberRecord].self, """
[{"id":"jaq","givenName":"Jaquelín","familyName":"Perez Asencion","fullName":"Jaquelín Perez Asencion","status":"ACTIVE",
  "locations":[{"locationId":"loc-oriente","locationName":"Oriente"},{"locationId":"loc-lolita","locationName":"Farmacia Lolita"}]},
 {"id":"dol","givenName":"Maria Dolores","familyName":"Santamaria","fullName":"Maria Dolores Santamaria","status":"ACTIVE",
  "locations":[{"locationId":"loc-oriente","locationName":"Oriente"}]},
 {"id":"noh","givenName":"Nohemi","familyName":"Chico","fullName":"Nohemi Chico","status":"ACTIVE",
  "locations":[{"locationId":"loc-oriente","locationName":"Oriente"}]},
 {"id":"other","givenName":"Ana","familyName":"Lolita","fullName":"Ana Lolita","status":"ACTIVE",
  "locations":[{"locationId":"loc-lolita","locationName":"Farmacia Lolita"}]}]
""")

private let config = decode(PayrollConfigEnvelope.self, """
{"data":[{"teamMemberId":"dol","included":true,"mode":"FIXED","fixedAmount":"1000","homeLocationId":"loc-oriente"},
         {"teamMemberId":"noh","included":true,"mode":"HOURS","fixedAmount":null,"homeLocationId":null}]}
""").data

private let jaqWeek = decode(PayrollSummaryRecord.self, """
{"teamMemberId":"jaq","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},"hourlyRate":25,"totalWorkedMinutes":2519,
 "totalCost":1049.58,"stores":[{"locationId":"loc-oriente","locationName":"Oriente","workedMinutes":2101,"cost":875.43},
 {"locationId":"loc-lolita","locationName":"Farmacia Lolita","workedMinutes":418,"cost":174.17}]}
""")

private let nohWeek = decode(PayrollSummaryRecord.self, """
{"teamMemberId":"noh","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},"hourlyRate":25,"totalWorkedMinutes":2580,
 "totalCost":1075,"stores":[{"locationId":"loc-oriente","locationName":"Oriente","workedMinutes":2580,"cost":1075}]}
""")

private func staff() -> PayrollStaff {
    PayrollStaff.make(members: members, config: config, summaries: [jaqWeek, nohWeek], storeId: "loc-oriente",
                      stores: [.init(id: "loc-oriente", name: "Oriente"), .init(id: "loc-lolita", name: "Farmacia Lolita")],
                      freq: .weekly)
}

struct PayrollStaffTests {
    @Test("given the store's team, should list who works here, by name, and not another store's people")
    func people() {
        #expect(staff().rows.map(\.id) == ["jaq", "dol", "noh"])
    }

    @Test("given Dolores FIXED $1,000 home Oriente, row 'Sueldo fijo por semana · todo se carga a Oriente' $1,000.00")
    func fixedHere() throws {
        let dol = try #require(staff().rows.first { $0.id == "dol" })
        #expect(dol.facts == "Sueldo fijo por semana · todo se carga a Oriente")
        #expect(dol.amountText == "$1,000.00")
        #expect(dol.isFixed && dol.isOn)
        #expect(dol.initials == "DS") // a leading María is part of a double name, as on the board
    }

    @Test("given Dolores' home changed to Lolita while editing Oriente's nómina, amount '—' and she leaves the estimate")
    func fixedElsewhere() throws {
        var s = staff()
        #expect(s.estimateText == "≈ $2,950.43 por semana · 3 personas")
        s.setHome("dol", "loc-lolita")
        let dol = try #require(s.rows.first { $0.id == "dol" })
        #expect(dol.amountText == "—")
        #expect(dol.facts == "Sueldo fijo · se paga en la nómina de Farmacia Lolita")
        #expect(s.estimateText == "≈ $1,950.43 por semana · 2 personas")
        #expect(s.changes == [PayrollConfigChange(teamMemberId: "dol", homeLocationId: "loc-lolita")])
    }

    @Test("given a person with no config row, she should show included, Por horas, with last week's hours here and elsewhere")
    func noConfigRow() throws {
        let jaq = try #require(staff().rows.first { $0.id == "jaq" })
        #expect(jaq.isOn && !jaq.isFixed)
        #expect(jaq.facts == "$25.00 por hora · última semana 35:01 h aquí (+6:58 h en Lolita)")
        #expect(jaq.amountText == "~$875.43")
    }

    @Test("given only Nohemi switched off, PUT body [{teamMemberId: noh, included: false}]")
    func switchOff() throws {
        var s = staff()
        s.setIncluded("noh", false)
        #expect(s.changes == [PayrollConfigChange(teamMemberId: "noh", included: false)])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s.changes)) as? [[String: Any]]
        #expect(json?.count == 1)
        #expect(json?.first?.count == 2)
        #expect(json?.first?["included"] as? Bool == false)
        let noh = try #require(s.rows.first { $0.id == "noh" })
        #expect(noh.facts == "No se incluye en ninguna nómina")
        #expect(noh.amountText == "")
        #expect(s.crewText == "2 personas (1 por horas, 1 sueldo fijo)")
        // Saved, then the rule's PUT failed: a retry doesn't send the people again.
        s.markSaved()
        #expect(s.changes.isEmpty)
    }

    @Test("given Jaquelín switched to Sueldo fijo, she should be charged here; Guardar waits for her amount, then sends it")
    func toFixed() {
        var s = staff()
        s.setMode("jaq", .fixed)
        #expect(!s.canSave)
        s.setFixedAmount("jaq", "1,050")
        #expect(s.canSave)
        #expect(s.changes == [PayrollConfigChange(teamMemberId: "jaq", mode: .fixed, fixedAmount: 1050, homeLocationId: "loc-oriente")])
        #expect(s.rows.first { $0.id == "jaq" }?.facts == "Sueldo fijo por semana · todo se carga a Oriente")
    }

    @Test("given Quincenal, the fixed salary should read 'por quincena'")
    func biweekly() {
        var s = staff()
        s.freq = .biweekly
        #expect(s.rows.first { $0.id == "dol" }?.facts == "Sueldo fijo por quincena · todo se carga a Oriente")
    }
}
