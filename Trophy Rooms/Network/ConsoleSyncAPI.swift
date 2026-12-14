import Foundation

/// Xbox, PlayStation and RetroAchievements sync: the viewer's played titles matched to releases,
/// and the import. Each server caches its preview for 15 minutes and only
/// takes ids from it, 1 to 10 per call. Steam has its own API, since it shows
/// playtime and owns copies.
enum ConsoleSyncAPI {
    static let gameFields = """
    id name lastPlayedAt earned total synced playedSinceSync
    release { id coverUrl edition { game { coverUrl } } }
    """

    static let resultFields = """
    success
    error { message field }
    games { id runId ticked trophyEarned error }
    """

    static let xboxPreview = """
    query XboxSyncPreview {
      xboxSyncPreview { status games { \(gameFields) } unmatched { id name } }
    }
    """

    static let playStationPreview = """
    query PlayStationSyncPreview {
      playStationSyncPreview { status games { \(gameFields) } unmatched { id name } }
    }
    """

    static let retroAchievementsPreview = """
    query RetroAchievementsSyncPreview {
      retroAchievementsSyncPreview { status games { \(gameFields) } unmatched { id name } }
    }
    """

    static let xboxSync = """
    mutation SyncXboxGames($ids: [String!]!) {
      syncXboxGames(ids: $ids) { \(resultFields) }
    }
    """

    static let playStationSync = """
    mutation SyncPlayStationGames($ids: [String!]!) {
      syncPlayStationGames(ids: $ids) { \(resultFields) }
    }
    """

    static let retroAchievementsSync = """
    mutation SyncRetroAchievementsGames($ids: [String!]!) {
      syncRetroAchievementsGames(ids: $ids) { \(resultFields) }
    }
    """
}

enum ConsoleSyncPlatform {
    case xbox, playStation, retroAchievements

    var previewQuery: String {
        switch self {
        case .xbox: ConsoleSyncAPI.xboxPreview
        case .playStation: ConsoleSyncAPI.playStationPreview
        case .retroAchievements: ConsoleSyncAPI.retroAchievementsPreview
        }
    }
    var previewField: String {
        switch self {
        case .xbox: "xboxSyncPreview"
        case .playStation: "playStationSyncPreview"
        case .retroAchievements: "retroAchievementsSyncPreview"
        }
    }
    var syncMutation: String {
        switch self {
        case .xbox: ConsoleSyncAPI.xboxSync
        case .playStation: ConsoleSyncAPI.playStationSync
        case .retroAchievements: ConsoleSyncAPI.retroAchievementsSync
        }
    }
    var syncField: String {
        switch self {
        case .xbox: "syncXboxGames"
        case .playStation: "syncPlayStationGames"
        case .retroAchievements: "syncRetroAchievementsGames"
        }
    }

    /// What a sync ticks, one and many
    var noun: (one: String, many: String) {
        self == .playStation ? ("PlayStation trophy", "PlayStation trophies") : ("achievement", "achievements")
    }

    /// One title per call (the API takes up to 10), so the counter moves after every game, about every 2 seconds
    static let batchSize = 1

    /// The ids in calls of at most `batchSize`, in order
    static func batches(_ ids: [String]) -> [[String]] {
        stride(from: 0, to: ids.count, by: batchSize).map { Array(ids[$0..<min($0 + batchSize, ids.count)]) }
    }
}

struct ConsoleSyncPreview: Decodable {
    /// A string, so a value added later reads as not ready instead of failing to decode
    let status: String
    let games: [ConsoleSyncGame]
    let unmatched: [ConsoleUnmatchedGame]
}

struct ConsoleSyncGame: Decodable, Identifiable {
    struct Release: Decodable {
        struct Edition: Decodable {
            struct Game: Decodable { let coverUrl: String? }
            let game: Game?
        }
        let coverUrl: String?
        let edition: Edition?
    }

    /// Xbox titleId, PlayStation npCommunicationId or RetroAchievements game ID
    let id: String
    /// The platform's name for it
    let name: String
    let lastPlayedAt: String?
    let earned: Int
    let total: Int
    let synced: Bool
    let playedSinceSync: Bool
    let release: Release

    var coverUrl: String? { release.coverUrl ?? release.edition?.game?.coverUrl }
}

struct ConsoleUnmatchedGame: Decodable, Identifiable {
    let id: String
    let name: String
}

struct ConsoleSyncResult: Decodable {
    struct Refusal: Decodable {
        let message: String?
        let field: String?
    }

    struct Game: Decodable, Identifiable {
        let id: String
        let runId: String?
        /// New ticks
        let ticked: Int
        let trophyEarned: Bool
        let error: String?
    }

    let success: Bool
    let error: Refusal?
    let games: [Game]
}

/// Linking PlayStation: a code for the profile's About Me, then a check that it's there
enum PlayStationLinkAPI {
    static let start = """
    mutation StartPlayStationLink($onlineId: String!) {
      startPlayStationLink(onlineId: $onlineId) { success code onlineId error { message } }
    }
    """
    static let verify = """
    mutation VerifyPlayStationLink {
      verifyPlayStationLink { success error { message } }
    }
    """
    static let unlink = """
    mutation UnlinkPlayStation {
      unlinkPlayStation { success error { message } }
    }
    """

    struct Start: Decodable {
        struct Refusal: Decodable { let message: String? }
        let success: Bool
        let code: String?
        let onlineId: String?
        let error: Refusal?
    }

    struct Result: Decodable {
        struct Refusal: Decodable { let message: String? }
        let success: Bool
        let error: Refusal?
    }
}

/// Linking RetroAchievements: the username and the person's own web API key, checked with RA in one step
enum RetroAchievementsLinkAPI {
    static let link = """
    mutation LinkRetroAchievements($username: String!, $apiKey: String!) {
      linkRetroAchievements(username: $username, apiKey: $apiKey) { success username error { message field } }
    }
    """
    static let unlink = """
    mutation UnlinkRetroAchievements {
      unlinkRetroAchievements { success error { message } }
    }
    """

    struct Link: Decodable {
        struct Refusal: Decodable {
            let message: String?
            let field: String?
        }
        let success: Bool
        let username: String?
        let error: Refusal?
    }
}
