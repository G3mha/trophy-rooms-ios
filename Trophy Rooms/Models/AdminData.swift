import Foundation

/// What the admin screens read. Ids are non-optional; every other field is
/// optional because the admin documents select different parts. Dates stay
/// the server's ISO 8601 strings.
nonisolated enum AdminData {
    struct Ref: Codable, Identifiable, Hashable {
        let id: String
        let name: String?
        let title: String?
        var label: String { name ?? title ?? "" }
    }

    struct Platform: Identifiable, Decodable {
        let id: String
        let name: String
        let slug: String?
        let kind: String?
        let hasReleases: Bool?
        let description: String?
        let consolePictureUrl: String?
        let launchDates: [Launch]?
        let compatibleWith: [Plays]?
    }

    struct Launch: Identifiable, Decodable {
        let id: String
        let region: String
        let date: String
    }

    struct Plays: Decodable, Identifiable {
        let method: String
        let note: String?
        let platform: Ref
        var id: String { platform.id + method }
    }

    struct GameRow: Identifiable, Decodable {
        let id: String
        let slug: String?
        let title: String?
        let type: String?
        let coverUrl: String?
        let releases: [ReleaseRow]?
    }

    struct ReleaseRow: Identifiable, Decodable {
        let id: String
        let platform: Ref?
    }

    struct Game: Identifiable, Decodable {
        let id: String
        let slug: String?
        let title: String
        let type: String?
        let description: String?
        let coverUrl: String?
        let developer: String?
        let publisher: String?
        let genre: String?
        let firstReleaseDate: String?
        let editions: [Edition]?
        let dlcs: [DLC]?
        let relations: [Relation]?
    }

    struct Edition: Identifiable, Decodable {
        let id: String
        let name: String
        let description: String?
        let isDefault: Bool?
        let includedDlcs: [IdOnly]?
        let releases: [Release]?
    }

    struct IdOnly: Identifiable, Decodable {
        let id: String
    }

    struct Release: Identifiable, Decodable {
        let id: String
        let coverUrl: String?
        let description: String?
        let platform: Ref?
        let releaseDates: [ReleaseDate]?
    }

    struct ReleaseDate: Decodable {
        let region: String
        let date: String
    }

    struct DLC: Identifiable, Decodable {
        let id: String
        let name: String
        let slug: String?
        let type: String?
        let description: String?
        let coverUrl: String?
        let soldForReleases: [IdOnly]?
    }

    struct Relation: Identifiable, Decodable {
        let id: String
        let kind: String?
        let fromGame: Ref?
        let toGame: Ref?
    }

    struct TrophyList: Identifiable, Decodable {
        let id: String
        let title: String
        let type: String?
        let visibility: String?
        let achievementCount: Int?
        let game: Ref?
        let dlc: Ref?
        let releases: [IdOnly]?
        let achievements: [Trophy]?
    }

    struct Trophy: Identifiable, Decodable {
        let id: String
        let title: String
        let description: String?
        let iconUrl: String?
        let tier: String?
    }

    struct Product: Identifiable, Decodable {
        let id: String
        let name: String
        let format: String?
        let variant: String?
        let frontImageUrl: String?
        let platform: Ref?
    }

    struct User: Identifiable, Decodable {
        let id: String
        let name: String?
        let email: String?
        let role: UserRole?
        var suspendedAt: String? = nil
        var suspensionReason: String? = nil
    }

    struct PageInfo: Decodable {
        let hasNextPage: Bool
        let endCursor: String?
    }
}
