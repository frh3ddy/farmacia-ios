import Foundation
@testable import FarmaciaKit

// Builders for the expense tests: JSON shaped like ops main 4f67b12, decoded by the real models.

func q(_ s: String?) -> String { s.map { "\"\($0)\"" } ?? "null" }

func person(_ id: String, _ name: String, mode: String = "HOURS", minutes: Int = 0, amount: String, rate: String? = nil,
            others: String = "[]") -> String {
    """
    {"teamMemberId":"\(id)","name":"\(name)","mode":"\(mode)","minutes":\(minutes),"amount":"\(amount)","rate":\(q(rate)),"otherStores":\(others)}
    """
}

func upcoming(
    _ name: String, kind: String = "FIXED", type: String = "UTILITIES", due: String, periodStart: String? = nil, periodEnd: String? = nil,
    amount: String?, estimate: Bool = false, auto: Bool = false, vendor: String? = nil, location: String? = "loc-oriente",
    ruleId: String = "r1", people: [String]? = nil, hasPayments: Bool? = nil, remindDays: Int? = nil
) -> UpcomingExpense {
    let peopleJSON = people.map { "[\($0.joined(separator: ","))]" } ?? "null"
    let payments = hasPayments.map { ",\"hasPayments\":\($0)" } ?? ""
    let remind = remindDays.map { "{\"daysBefore\":\($0),\"time\":\"09:00\"}" } ?? "null"
    let json = """
    {"id":"\(ruleId):\(due)","ruleId":"\(ruleId)","dueDate":"\(due)","overdue":false,"autoPaid":\(auto),"name":"\(name)",
     "type":"\(type)","vendor":\(q(vendor)),"locationId":\(q(location)),"kind":"\(kind)",
     "periodStart":"\(periodStart ?? due)","periodEnd":"\(periodEnd ?? due)","remind":\(remind),
     "amount":\(q(amount)),"amountIsEstimate":\(estimate),"payroll":\(peopleJSON)\(payments)}
    """
    return try! JSONDecoder().decode(UpcomingExpense.self, from: Data(json.utf8))
}

func rule(
    _ id: String = "r1", freq: String = "MONTHLY", day: Int? = nil, weekday: Int? = nil, kind: String = "FIXED",
    periodRule: String = "DUE_MONTH", type: String = "UTILITIES", name: String = "Regla", location: String? = "loc-oriente"
) -> RecurringRule {
    let json = """
    {"id":"\(id)","locationId":\(q(location)),"type":"\(type)","name":"\(name)","vendor":null,"kind":"\(kind)","amount":null,
     "freq":"\(freq)","dayOfMonth":\(day.map(String.init) ?? "null"),"weekday":\(weekday.map(String.init) ?? "null"),
     "periodRule":"\(periodRule)","autoPaid":false,"paused":false}
    """
    return try! JSONDecoder().decode(RecurringRule.self, from: Data(json.utf8))
}

/// An expense as GET /expenses sends it. `date` is the payment instant; period days are date-only.
func expense(
    _ id: String, type: String = "OTHER", amount: String, date: String, periodStart: String? = nil, periodEnd: String? = nil,
    paid: Bool = true, recurring: String? = nil, location: String? = "loc-oriente", who: String? = nil,
    description: String? = nil, vendor: String? = nil, team: String? = nil
) -> ExpenseRecord {
    let json = """
    {"id":"\(id)","locationId":\(q(location)),"type":"\(type)","amount":"\(amount)","date":"\(date)",
     "periodStart":\(q(periodStart.map { "\($0)T00:00:00.000Z" })),"periodEnd":\(q(periodEnd.map { "\($0)T00:00:00.000Z" })),
     "teamMemberId":\(q(team)),"recurringExpenseId":\(q(recurring)),"occurrenceDate":null,
     "description":\(q(description)),"vendor":\(q(vendor)),"isPaid":\(paid),"createdByName":\(q(who))}
    """
    return try! JSONDecoder().decode(ExpenseRecord.self, from: Data(json.utf8))
}
