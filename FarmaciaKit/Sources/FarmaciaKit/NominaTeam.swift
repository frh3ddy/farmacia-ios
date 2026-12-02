import Foundation

// MARK: - Nómina team (S24 step 3, D1, D9)
//
// The people chips and "En turno ahora". On ops main GET /labor/team-members isn't
// scoped (a manager gets the whole business); the filter here makes that a no-op
// once fix/team-members-manager-scope merges.

/// What the screen reads: one store, or every store (owner only).
public enum NominaScope: Equatable, Sendable {
    case store(String)
    case all

    /// Managers and accountants act on the session store only; the owner may pick "Todas".
    public static func make(role: StaffRole, storeId: String, wantsAll: Bool) -> NominaScope {
        role == .owner && wantsAll ? .all : .store(storeId)
    }

    public var storeId: String? {
        if case .store(let id) = self { return id }
        return nil
    }

    func includes(_ locationId: String?) -> Bool {
        switch self {
        case .all: true
        case .store(let id): locationId == id
        }
    }
}

public struct NominaTeam: Equatable, Sendable {
    public struct Chip: Equatable, Sendable, Identifiable {
        public let id: String
        public let fullName: String
        public let short: String
        public let initials: String
        public let isLive: Bool
    }

    public struct LiveRow: Equatable, Sendable, Identifiable {
        public var id: String { teamMemberId }
        public let teamMemberId: String
        public let name: String
        /// "en Oriente · desde 2:55 p.m."
        public let detail: String
        /// "0:47 h", to the fetch time (no ticking).
        public let duration: String
        public let accessibilityLabel: String
    }

    public let chips: [Chip]
    public let live: [LiveRow]
    /// "act. 3:42 p.m."
    public let asOf: String

    public static func make(members: [TeamMemberRecord], active: [ActiveShiftRecord], scope: NominaScope,
                            storeNames: [String: String], fetchedAt: Date) -> NominaTeam {
        let liveHere = active.filter { scope.includes($0.locationId) }
        let liveIds = Set(liveHere.map(\.teamMemberId))
        var people: [(id: String, name: String)] = members
            .filter { m in scope.storeId.map { m.works(at: $0) } ?? true }
            .map { ($0.id, $0.fullName.isEmpty ? "\($0.givenName) \($0.familyName)" : $0.fullName) }
        for shift in liveHere where !people.contains(where: { $0.id == shift.teamMemberId }) {
            people.append((shift.teamMemberId, shift.displayName))
        }
        let chips = people
            .map { p in
                let trimmed = p.name.trimmingCharacters(in: .whitespaces)
                let name = trimmed.isEmpty ? ActiveShiftRecord.unnamed : trimmed
                return Chip(id: p.id, fullName: name, short: name == ActiveShiftRecord.unnamed ? name : DueRow.shortName(name),
                            initials: PayrollStaff.initials(name), isLive: liveIds.contains(p.id))
            }
            .sorted { a, b in
                if a.isLive != b.isLive { return a.isLive }
                let order = a.short.compare(b.short, options: [.caseInsensitive, .diacriticInsensitive])
                return order == .orderedSame ? a.id < b.id : order == .orderedAscending
            }
        let live = liveHere.sorted { $0.startAt < $1.startAt }.map { shift in
            let name = chips.first { $0.id == shift.teamMemberId }?.fullName ?? shift.displayName
            let store = storeNames[shift.locationId] ?? "otra sucursal"
            let since = StoreClock.time(shift.startAt)
            let minutes = max(0, Int(fetchedAt.timeIntervalSince(shift.startAt) / 60))
            return LiveRow(teamMemberId: shift.teamMemberId, name: name, detail: "en \(store) · desde \(since)",
                           duration: ExpenseFormat.hours(minutes: minutes),
                           accessibilityLabel: "\(name) en turno desde \(since), ver su nómina")
        }
        return NominaTeam(chips: chips, live: live, asOf: "act. \(StoreClock.time(fetchedAt))")
    }
}
