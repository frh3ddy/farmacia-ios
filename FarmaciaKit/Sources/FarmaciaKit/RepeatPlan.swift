import Foundation

// MARK: - Se repite (S22 step 5, D6)
//
// The rule created with an expense and the calls that follow it. Creating the
// rule comes first so the payment can be booked as its occurrence.

/// The body of POST /expenses/recurring for a FIXED rule.
public struct CreateRecurringRuleRequest: Encodable, Equatable, Sendable {
    public var general: Bool
    public var name: String
    public var type: ExpenseCategory
    public var amount: Decimal
    public var freq: RecurringFrequency
    public var dayOfMonth: Int?
    public var weekday: Int?
    public var startDate: StoreDay
    public var remindDaysBefore: Int?
    public var vendor: String?
    /// The store's id for a store rule; nil only when the caller didn't know it.
    public var locationId: String?

    private enum CodingKeys: String, CodingKey {
        case locationId, name, type, kind, amount, freq, dayOfMonth, weekday, startDate, periodRule, remindDaysBefore, remindTime, vendor
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if general { try c.encodeNil(forKey: .locationId) } else { try c.encodeIfPresent(locationId, forKey: .locationId) }
        try c.encode(name, forKey: .name)
        try c.encode(type.rawValue, forKey: .type)
        try c.encode(RecurringKind.fixed.rawValue, forKey: .kind)
        try c.encode(amount, forKey: .amount)
        try c.encode(freq.rawValue, forKey: .freq)
        try c.encodeIfPresent(dayOfMonth, forKey: .dayOfMonth)
        try c.encodeIfPresent(weekday, forKey: .weekday)
        try c.encode(startDate.string, forKey: .startDate)
        try c.encode(RecurringPeriodRule.dueMonth.rawValue, forKey: .periodRule)
        if let remindDaysBefore {
            try c.encode(remindDaysBefore, forKey: .remindDaysBefore)
            try c.encode("09:00", forKey: .remindTime)
        } else {
            try c.encodeNil(forKey: .remindDaysBefore)
        }
        try c.encodeIfPresent(vendor, forKey: .vendor)
    }
}

public struct RepeatPlan: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case createRule
        /// Book the payment as this due date of the new rule.
        case payOccurrence(StoreDay)
        /// A plain POST /expenses (the date isn't one of the rule's due dates).
        case createExpense
    }

    public let steps: [Step]

    /// "<ruleId>:<date>" for the `.payOccurrence` step.
    public func occurrenceId(ruleId: String) -> String? {
        for case .payOccurrence(let day) in steps { return "\(ruleId):\(day.string)" }
        return nil
    }
}

extension ExpenseDraft {
    private var repeatOffered: Bool { repeats && canRepeat && !isOffline && canSave }

    private var ruleDayOfMonth: Int? {
        switch repeatFreq {
        case .weekly, .biweekly: nil
        default: repeatDay ?? date.day
        }
    }

    private var ruleWeekday: Int? {
        switch repeatFreq {
        case .weekly, .biweekly: repeatWeekday ?? date.weekday
        default: nil
        }
    }

    private var ruleDueDates: [StoreDay] {
        RecurrenceDates.dueDates(freq: repeatFreq, dayOfMonth: ruleDayOfMonth, weekday: ruleWeekday, start: date, until: date.adding(days: 800))
    }

    /// The rule to create, or nil when this expense doesn't repeat.
    public var ruleRequest: CreateRecurringRuleRequest? {
        guard repeatOffered, let type, let amount else { return nil }
        let name = what.trimmingCharacters(in: .whitespacesAndNewlines)
        let seller = vendor.trimmingCharacters(in: .whitespacesAndNewlines)
        return CreateRecurringRuleRequest(
            general: isEffectivelyGeneral, name: name.isEmpty ? Self.chips.first { $0.type == type }?.label ?? type.title : name,
            type: type, amount: amount, freq: repeatFreq, dayOfMonth: ruleDayOfMonth, weekday: ruleWeekday, startDate: date,
            remindDaysBefore: remindDaysBefore, vendor: seller.isEmpty ? nil : seller, locationId: storeId)
    }

    /// Paid on a due date: the payment is that occurrence. Paid on another day: a plain expense.
    /// Owed: the rule alone, its first occurrence is the bill.
    public var repeatPlan: RepeatPlan? {
        guard repeatOffered else { return nil }
        guard isPaid else { return RepeatPlan(steps: [.createRule]) }
        return RepeatPlan(steps: [.createRule, ruleDueDates.first == date ? .payOccurrence(date) : .createExpense])
    }

    /// "Próximo": the next due date after a payment, or the first one (the due day) when owed.
    public var nextText: String? {
        guard repeatOffered || (repeats && canRepeat && canSave) else { return nil }
        let next = ruleDueDates.first { isPaid ? $0 > date : $0 >= date }
        guard let next else { return nil }
        return repeatFreq == .weekly || repeatFreq == .biweekly ? next.longText : next.shortText
    }

    /// The POST /expenses/upcoming/:id/pay body for the `.payOccurrence` step.
    public var payOccurrenceRequest: PayRequest? {
        guard let amount, repeatPlan?.steps.contains(.payOccurrence(date)) == true else { return nil }
        let note = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let period = period
        return PayRequest(date: date.string, amount: amount, reference: note.isEmpty ? nil : note, clientRequestId: clientRequestId,
                          periodStart: period?.start.string, periodEnd: period?.end.string)
    }
}
