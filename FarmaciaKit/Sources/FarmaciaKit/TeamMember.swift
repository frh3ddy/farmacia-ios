import Foundation

// GET /labor/team-members (ops labor.controller.ts listTeamMembers): { success, count, data }.

public struct TeamMemberRecord: Decodable, Identifiable, Hashable, Sendable {
    public struct Store: Decodable, Hashable, Sendable {
        public let locationId: String
        public let locationName: String
    }

    public let id: String
    public let givenName: String
    public let familyName: String
    public let fullName: String
    public let status: String?
    /// The open stores Square assigns them to.
    public let locations: [Store]

    private enum CodingKeys: String, CodingKey { case id, givenName, familyName, fullName, status, locations }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        givenName = try c.decodeIfPresent(String.self, forKey: .givenName) ?? ""
        familyName = try c.decodeIfPresent(String.self, forKey: .familyName) ?? ""
        fullName = try c.decodeIfPresent(String.self, forKey: .fullName) ?? ""
        status = try c.decodeIfPresent(String.self, forKey: .status)
        locations = try c.decodeIfPresent([Store].self, forKey: .locations) ?? []
    }

    public func works(at locationId: String) -> Bool { locations.contains { $0.locationId == locationId } }
}

public struct TeamMembersEnvelope: Decodable, Sendable { public let data: [TeamMemberRecord] }
