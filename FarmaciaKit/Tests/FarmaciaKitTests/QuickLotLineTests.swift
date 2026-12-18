import Testing
import Foundation
@testable import FarmaciaKit

struct QuickLotLineTests {
    private let expiry = LocalDay.date(from: "2027-06-15")!

    @Test func lotUnitsExpiryAndCost() {
        let line = QuickLotLine.text(batchNumber: "L-2405", quantity: 26, expiry: expiry, unitCost: "11.22", canViewCosts: true)
        #expect(line == "L-2405 · 26 uds · cad. \(Expiry.display(expiry)) · \(ReportFormat.currency("11.22"))")
    }

    @Test func cashiersNeverSeeTheCost() {
        let line = QuickLotLine.text(batchNumber: "L-2405", quantity: 1, expiry: expiry, unitCost: "11.22", canViewCosts: false)
        #expect(line == "L-2405 · 1 ud · cad. \(Expiry.display(expiry))")
    }

    @Test func aLotWithoutNumberOrExpiryStillReads() {
        #expect(QuickLotLine.text(batchNumber: nil, quantity: 4, expiry: nil, unitCost: "8", canViewCosts: true)
                == "Sin lote · 4 uds · sin caducidad · \(ReportFormat.currency("8"))")
    }
}
