import Foundation

/// Steam sync: the viewer's Steam games matched to PC releases, and the import.
/// The server reads ownership from Steam and caches it for 15 minutes, and
/// syncSteamGames only takes app ids from that cache, 1 to 10 per call.
enum SteamSyncAPI {
    static let preview = """
    query SteamSyncPreview {
      steamSyncPreview {
        status
        games {
          appId name playtimeMinutes lastPlayedAt synced playedSinceSync
          release { id coverUrl edition { game { coverUrl } } }
        }
        unmatched { appId name }
      }
    }
    """

    static let sync = """
    mutation SyncSteamGames($appIds: [Int!]!) {
      syncSteamGames(appIds: $appIds) {
        success
        error { message field }
        games { appId runId ticked trophyEarned error }
      }
    }
    """

    static let batchSize = 10

    /// The ids in calls of at most `batchSize`, in order
    static func batches(_ ids: [Int]) -> [[Int]] {
        stride(from: 0, to: ids.count, by: batchSize).map { Array(ids[$0..<min($0 + batchSize, ids.count)]) }
    }
}

struct SteamSyncPreview: Decodable {
    /// READY, NOT_CONNECTED or NO_GAMES. A string, so a value added later reads as not ready instead of failing to decode
    let status: String
    let games: [SteamSyncGame]
    let unmatched: [SteamUnmatchedGame]
}

struct SteamSyncGame: Decodable, Identifiable {
    struct Release: Decodable {
        struct Edition: Decodable {
            struct Game: Decodable { let coverUrl: String? }
            let game: Game?
        }
        let id: String
        let coverUrl: String?
        let edition: Edition?
    }

    let appId: Int
    /// Steam's name for it
    let name: String
    let playtimeMinutes: Int
    let lastPlayedAt: String?
    /// The viewer already has a Steam copy of the release
    let synced: Bool
    let playedSinceSync: Bool
    let release: Release

    var id: Int { appId }
    var coverUrl: String? { release.coverUrl ?? release.edition?.game?.coverUrl }
}

struct SteamUnmatchedGame: Decodable, Identifiable {
    let appId: Int
    let name: String

    var id: Int { appId }
}

struct SteamSyncResult: Decodable {
    struct Refusal: Decodable {
        let message: String?
        let field: String?
    }

    struct Game: Decodable, Identifiable {
        let appId: Int
        let runId: String?
        /// New ticks
        let ticked: Int
        let trophyEarned: Bool
        let error: String?

        var id: Int { appId }
    }

    let success: Bool
    let error: Refusal?
    let games: [Game]
}
