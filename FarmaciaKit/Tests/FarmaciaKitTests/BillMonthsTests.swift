import Foundation
import Testing
@testable import FarmaciaKit

/// A bill's months: the rule that ends in the month it's paid, bills due later than the month, and
/// correcting the months of a saved payment. Luz: every 2 months, due the 27th.
@Suite("The months a bill counts in")
struct BillMonthsTests {
    private let december = MonthYear(year: 2026, month: 12)
    private let today = StoreDay("2026-12-27")!
    private let february = upcoming("Luz (CFE)", kind: "VARIES", due: "2027-02-27", periodStart: "2026-12-01", periodEnd: "2027-01-31",
                                    amount: "319", estimate: true)

    private func month(_ upcoming: [UpcomingExpense], expenses: [ExpenseRecord] = []) -> ExpenseMonth {
        .make(expenses: expenses, general: [], upcoming: upcoming, payrollUnavailable: false, month: december, today: today,
              storeName: "Oriente", canSeeGeneral: true)
    }

    // MARK: Gastos

    @Test("given a bill of December due in February, Falta pagar should count its half and say when it's due")
    func laterBill() {
        let m = month([february])
        #expect(m.owedText == "~$159.50")
        #expect(m.owedCountText == "1 gasto · vence el 27 feb")
    }

    @Test("given several due after the month, should say when the first one is")
    func laterBills() {
        let water = upcoming("Agua", due: "2027-01-05", periodStart: "2026-12-01", periodEnd: "2026-12-31", amount: "300", ruleId: "r2")
        #expect(month([february, water]).owedCountText == "2 gastos · el primero vence el 5 ene")
    }

    @Test("given a past month's bill whose date also passed, should say it was due")
    func overdue() {
        let water = upcoming("Agua", due: "2026-12-05", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "300", ruleId: "r2")
        let gas = upcoming("Gas", due: "2026-12-27", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "300", ruleId: "r3")
        func november(_ bills: [UpcomingExpense]) -> String {
            ExpenseMonth.make(expenses: [], general: [], upcoming: bills, payrollUnavailable: false, month: MonthYear(year: 2026, month: 11),
                              today: today, storeName: "Oriente", canSeeGeneral: true).owedCountText
        }
        #expect(november([water]) == "1 gasto · venció el 5 dic")
        #expect(november([water, gas]) == "2 gastos · el primero venció el 5 dic")
        #expect(november([gas]) == "1 gasto · vence hoy")
    }

    @Test("given one due within the month, the caption stays")
    func mixed() {
        let water = upcoming("Agua", due: "2026-12-30", periodStart: "2026-12-01", periodEnd: "2026-12-31", amount: "300", ruleId: "r2")
        #expect(month([february, water]).owedCountText == "2 gastos de diciembre")
    }

    @Test("Por pagar still lists only what's due in 30 days")
    func dueSoon() {
        let list = [february, upcoming("Agua", due: "2027-01-26", amount: "1"), upcoming("Gas", due: "2027-01-27", amount: "1"),
                    upcoming("Renta", due: "2026-12-01", amount: "1")]
        #expect(list.dueSoon(today: today).map(\.name) == ["Agua", "Renta"])
    }

    @Test("the list is asked for far enough ahead to reach a yearly bill")
    func horizon() {
        #expect(ExpenseQuery.upcoming(locationId: "a", days: ExpenseQuery.farthestDays)["days"] == "366")
    }

    // MARK: Regla

    @Test("given a bill every 2 months or yearly, should offer the months up to the payment's")
    func options() throws {
        for freq in ["BIMONTHLY", "YEARLY"] {
            let draft = RecurringDraft(rule: rule(freq: freq, day: 27, periodRule: "BILL_MONTHS_WITH_DUE"), estimate: nil, overdue: 0,
                                       storeId: "loc-oriente", storeName: "Oriente", today: today, storeHasPayroll: false)
            #expect(draft.periodOptions.last?.value == .billMonthsWithDue)
            #expect(draft.effectivePeriodRule == .billMonthsWithDue)
        }
    }

    @Test("given a monthly or weekly bill, that option is the month it's due")
    func otherFrequencies() {
        var draft = RecurringDraft(rule: rule(freq: "BIMONTHLY", day: 27, periodRule: "BILL_MONTHS_WITH_DUE"), estimate: nil, overdue: 0,
                                   storeId: "loc-oriente", storeName: "Oriente", today: today, storeHasPayroll: false)
        #expect(draft.periodHint == "Ej.: lo que pagas el 27 dic cuenta en noviembre y diciembre.")
        for freq in [RecurringFrequency.monthly, .weekly, .biweekly] {
            draft.setFrequency(freq)
            #expect(!draft.periodOptions.contains { $0.value == .billMonthsWithDue })
            #expect(draft.effectivePeriodRule == .dueMonth)
        }
    }

    @Test("the API refuses it for weekly bills: neither a new one nor an edit that only changes how often sends it",
          arguments: [RecurringFrequency.weekly, .biweekly])
    func neverSentForWeekly(freq: RecurringFrequency) throws {
        func sent(_ body: some Encodable) throws -> String? {
            (try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])?["periodRule"] as? String
        }
        var edited = RecurringDraft(rule: rule(freq: "BIMONTHLY", day: 27, periodRule: "BILL_MONTHS_WITH_DUE"), estimate: nil, overdue: 0,
                                    storeId: "loc-oriente", storeName: "Oriente", today: today, storeHasPayroll: false)
        edited.setFrequency(freq)
        #expect(try sent(edited.updateBody) == "DUE_MONTH")
        #expect(try sent(edited.createBody) == "DUE_MONTH")
    }

    @Test("given an existing bill's rule changes, should say what happens to payments already recorded")
    func ruleChange() {
        var draft = RecurringDraft(rule: rule(freq: "BIMONTHLY", day: 27, periodRule: "BILL_MONTHS"), estimate: nil, overdue: 0,
                                   storeId: "loc-oriente", storeName: "Oriente", today: today, storeHasPayroll: false)
        #expect(draft.periodChangeNote == nil)
        draft.periodRule = .billMonthsWithDue
        #expect(draft.periodChangeNote == "Cambia los próximos pagos. Si uno ya registrado cuenta en otros meses, tócalo en Gastos para corregirlo.")
    }

    @Test("a bill under that rule can take the dates on the receipt")
    func payable() {
        #expect(PayDraft(february, rule: rule(freq: "BIMONTHLY", day: 27, periodRule: "BILL_MONTHS_WITH_DUE"), storeName: "Oriente",
                         today: today, canJoinOtherStores: false).isBill)
    }

    // MARK: Corregir

    private let paid = expense("e1", type: "UTILITIES", amount: "319.00", date: "2026-12-27T18:00:00.000Z",
                               periodStart: "2026-10-01", periodEnd: "2026-11-30", recurring: "r1", description: "Luz (CFE)")

    @Test("given a payment's months are corrected, should say how it splits and send only the dates")
    func correct() throws {
        var draft = try #require(ExpensePeriodDraft(paid))
        #expect(draft.hint == "Cuenta en octubre y noviembre: $159.50 cada mes.")
        #expect(!draft.canSave)
        draft.from = StoreDay("2026-11-01")!
        draft.to = StoreDay("2026-12-31")!
        #expect(draft.hint == "Cuenta en noviembre y diciembre: $159.50 cada mes.")
        #expect(draft.canSave)
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft.request)) as? [String: String]
        #expect(body == ["periodStart": "2026-11-01", "periodEnd": "2026-12-31"])
    }

    @Test("given the dates cross, should say so and not save")
    func crossed() throws {
        var draft = try #require(ExpensePeriodDraft(paid))
        draft.from = StoreDay("2026-12-02")!
        #expect(draft.hint == "El fin del periodo no puede ser antes del inicio.")
        #expect(!draft.canSave)
    }

    @Test("given one month, or parts of months, should say the amounts")
    func uneven() throws {
        var draft = try #require(ExpensePeriodDraft(paid))
        draft.from = StoreDay("2026-11-01")!
        #expect(draft.hint == "Cuenta completo en noviembre.")
        draft.from = StoreDay("2026-10-17")!
        #expect(draft.hint.hasPrefix("Cuenta en octubre y noviembre: $") && draft.hint.contains(" + $"))
    }

    @Test("payroll's week can't be moved, so its row doesn't open")
    func payroll() {
        let week = expense("p1", type: "PAYROLL", amount: "10", date: "2026-12-27T18:00:00.000Z", periodStart: "2026-12-14", periodEnd: "2026-12-20")
        #expect(ExpensePeriodDraft(week) == nil)
        let gas = expense("g1", type: "UTILITIES", amount: "10", date: "2026-12-27T18:00:00.000Z")
        #expect(month([], expenses: [week, gas]).rows.filter(\.canCorrectMonths).map(\.id) == ["g1"])
    }
}
