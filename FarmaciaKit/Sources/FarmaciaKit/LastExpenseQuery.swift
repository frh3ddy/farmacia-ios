import Foundation

extension ExpenseQuery {
    /// GET /expenses for "La última vez" (S22 D7): the newest paid expense of a type.
    /// `isPaid=true` so a bill still owed with a later date isn't taken as the last one.
    public static func last(type: ExpenseCategory, locationId: String?, general: Bool) -> [String: String] {
        var q = ["type": type.rawValue, "isPaid": "true", "limit": "1"]
        if general { q["scope"] = "general" } else if let locationId { q["locationId"] = locationId }
        return q
    }
}
