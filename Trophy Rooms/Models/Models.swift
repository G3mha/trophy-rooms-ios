import Foundation

// MARK: - Achievement Tier

enum AchievementTier: String, Codable, CaseIterable {
    case BRONZE
    case SILVER
    case GOLD
    case PLATINUM
}

// MARK: - Platform

struct Platform: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String?
}

// MARK: - Game Models

struct Achievement: Identifiable, Codable {
    let id: String
    let title: String
    let description: String?
    let iconUrl: String?
    let tier: AchievementTier?
    let isCompleted: Bool?
    // Share of the game's players who earned it, 0 to 100. Nil when nobody
    // has the game in their library.
    let earnedPercent: Double?
    let achievementSetId: String
}

// MARK: - Player Display Names

/// The label to show for a user in a public list.
///
/// Public feeds carry only a name and an id - never an email address - so
/// players who have not set a name get a short handle from their id instead.
func playerDisplayName(_ name: String?, id: String) -> String {
    if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
        return name
    }
    return "Player \(id.suffix(3).uppercased())"
}

// MARK: - Leaderboard Models

struct LeaderboardEntry: Codable, Identifiable {
    let rank: Int
    let userId: String
    let userName: String?
    let value: Int
    let secondaryValue: Int?

    var id: String { "\(rank)-\(userId)" }
    var displayName: String { playerDisplayName(userName, id: userId) }
}

struct FastestCompletionEntry: Codable, Identifiable {
    let rank: Int
    let userId: String
    let userName: String?
    let gameId: String
    let gameSlug: String?
    let gameTitle: String
    let platformName: String?
    let releaseId: String?
    let completionTimeHours: Float
    let completedAt: String

    var id: String { "\(rank)-\(userId)-\(gameId)" }
    var displayName: String { playerDisplayName(userName, id: userId) }
}

// MARK: - Activity Models

/// One feed entry. `type` is the API's "RUN" or "TROPHY" (a Platinum). The
/// computed properties are the names ActivityFeedRow reads: a run's line is its
/// status, and it has no tier.
struct ActivityEntry: Codable, Identifiable {
    let id: String
    let type: String
    let userId: String
    let userName: String?
    let gameSlug: String?
    /// The schema allows null; the row reads a String, so a missing title becomes "a game"
    let gameTitle: String
    let releaseId: String?
    let runStatus: String?
    let happenedAt: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        userId = try c.decode(String.self, forKey: .userId)
        userName = try c.decodeIfPresent(String.self, forKey: .userName)
        gameSlug = try c.decodeIfPresent(String.self, forKey: .gameSlug)
        gameTitle = try c.decodeIfPresent(String.self, forKey: .gameTitle) ?? "a game"
        releaseId = try c.decodeIfPresent(String.self, forKey: .releaseId)
        runStatus = try c.decodeIfPresent(String.self, forKey: .runStatus)
        happenedAt = try c.decodeIfPresent(String.self, forKey: .happenedAt)
    }

    var displayName: String { playerDisplayName(userName, id: userId) }

    var earnedAt: String { happenedAt ?? "" }
    var achievementTitle: String? { runStatus == "COMPLETED" ? "Completed" : "Started playing" }
    var achievementTier: AchievementTier? { nil }
}

// MARK: - Buylist Models

enum BuylistSortOption: String, CaseIterable, Identifiable, SortOptionProtocol {
    case priorityDesc = "PRIORITY_DESC"
    case priorityAsc = "PRIORITY_ASC"
    case dateAddedDesc = "ADDED_AT_DESC"
    case dateAddedAsc = "ADDED_AT_ASC"
    case priceDesc = "PRICE_DESC"
    case priceAsc = "PRICE_ASC"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .priorityDesc: return "Priority (high first)"
        case .priorityAsc: return "Priority (low first)"
        case .dateAddedDesc: return "Date added (newest)"
        case .dateAddedAsc: return "Date added (oldest)"
        case .priceDesc: return "Price (high to low)"
        case .priceAsc: return "Price (low to high)"
        }
    }

    var shortTitle: String {
        switch self {
        case .priorityDesc: return "Priority"
        case .priorityAsc: return "Priority"
        case .dateAddedDesc: return "Newest"
        case .dateAddedAsc: return "Oldest"
        case .priceDesc: return "Price"
        case .priceAsc: return "Price"
        }
    }
}

// MARK: - Collection Sort Option

enum CollectionSortOption: String, CaseIterable, Identifiable, SortOptionProtocol {
    case titleAsc = "TITLE_ASC"
    case titleDesc = "TITLE_DESC"
    case dateAddedDesc = "ADDED_AT_DESC"
    case dateAddedAsc = "ADDED_AT_ASC"
    case regionAsc = "REGION_ASC"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .titleAsc: return "Title (A-Z)"
        case .titleDesc: return "Title (Z-A)"
        case .dateAddedDesc: return "Date added (newest)"
        case .dateAddedAsc: return "Date added (oldest)"
        case .regionAsc: return "Region"
        }
    }

    var shortTitle: String {
        switch self {
        case .titleAsc, .titleDesc: return "Title"
        case .dateAddedDesc: return "Newest"
        case .dateAddedAsc: return "Oldest"
        case .regionAsc: return "Region"
        }
    }
}

enum BuylistPriority: String, Codable, CaseIterable {
    case HIGH
    case MEDIUM
    case LOW

    var displayName: String {
        switch self {
        case .HIGH: return "High"
        case .MEDIUM: return "Medium"
        case .LOW: return "Low"
        }
    }

    var iconName: String {
        switch self {
        case .HIGH: return "arrow.up"
        case .MEDIUM: return "arrow.right"
        case .LOW: return "arrow.down"
        }
    }

    var color: String {
        switch self {
        case .HIGH: return "red"
        case .MEDIUM: return "orange"
        case .LOW: return "green"
        }
    }
}

// MARK: - Library Models

enum GameStatus: String, Codable, CaseIterable {
    case BACKLOG
    case PLAYING
    case PAUSED
    case COMPLETED
    case DROPPED

    var displayName: String {
        switch self {
        case .BACKLOG: return "Backlog"
        case .PLAYING: return "Playing"
        case .PAUSED: return "Paused"
        case .COMPLETED: return "Completed"
        case .DROPPED: return "Dropped"
        }
    }

    var iconName: String {
        switch self {
        case .BACKLOG: return "tray"
        case .PLAYING: return "play.circle"
        case .PAUSED: return "pause.circle"
        case .COMPLETED: return "checkmark.circle"
        case .DROPPED: return "xmark.circle"
        }
    }

    var color: String {
        switch self {
        case .BACKLOG: return "blue"
        case .PLAYING: return "green"
        case .PAUSED: return "orange"
        case .COMPLETED: return "purple"
        case .DROPPED: return "gray"
        }
    }
}

// MARK: - Play Journal Models

struct PlayStats: Codable {
    let totalMinutes: Int
    let sessionCount: Int
    let daysLogged: Int
    let currentStreakDays: Int
    let thisWeekMinutes: Int
}

/// Formats minutes as "2h 15m" / "45m"
func formatPlayMinutes(_ minutes: Int) -> String {
    let hours = minutes / 60
    let mins = minutes % 60
    if hours > 0 && mins > 0 { return "\(hours)h \(mins)m" }
    if hours > 0 { return "\(hours)h" }
    return "\(mins)m"
}

// MARK: - Collection Models

enum GameRegion: String, Codable, CaseIterable {
    case NTSC_U
    case PAL
    case NTSC_J
    case OTHER

    var displayName: String {
        switch self {
        case .NTSC_U: return "NTSC-U"
        case .PAL: return "PAL"
        case .NTSC_J: return "NTSC-J"
        case .OTHER: return "Other"
        }
    }
}

// MARK: - Game Group (for consolidated display - maps to GameFamily concept)

struct PlatformsResponse: Decodable {
    let platforms: [Platform]
}

// MARK: - Leaderboard Responses

struct LeaderboardResponse: Decodable {
    let leaderboardByTrophies: [LeaderboardEntry]?
    let leaderboardByAchievements: [LeaderboardEntry]?
    let leaderboardByGamesPlayed: [LeaderboardEntry]?
}

struct FastestCompletionsResponse: Decodable {
    let fastestCompletions: [FastestCompletionEntry]
}

// MARK: - Activity Response

struct ActivityResponse: Decodable {
    let activityFeed: [ActivityEntry]
}

// MARK: - User Profile Models

struct UserProfileStats: Codable {
    let goldCount: Int
    let silverCount: Int
    let bronzeCount: Int
    let completionRate: Float
}

// MARK: - Admin Models

enum UserRole: String, Codable, CaseIterable {
    case USER
    case TRUSTED
    case ADMIN

    var displayName: String {
        switch self {
        case .USER: return "User"
        case .TRUSTED: return "Trusted"
        case .ADMIN: return "Admin"
        }
    }
}

struct CurrentUser: Decodable {
    let id: String
    let role: UserRole
    /// Set while an admin has the account suspended
    let suspendedAt: String?
    let suspensionReason: String?
}

struct CurrentUserResponse: Decodable {
    let me: CurrentUser?
}

// MARK: - DLC Models

enum DLCType: String, Codable, CaseIterable {
    case DLC
    case EXPANSION
    case FREE_UPDATE

    var displayName: String {
        switch self {
        case .DLC: return "DLC"
        case .EXPANSION: return "Expansion"
        case .FREE_UPDATE: return "Free Update"
        }
    }
}

// MARK: - Game Type (Fangames/ROM Hacks/Mods)

enum GameType: String, Codable, CaseIterable {
    case BASE_GAME
    case FANGAME
    case ROM_HACK
    case MOD
    case DLC
    case EXPANSION

    var displayName: String {
        switch self {
        case .BASE_GAME: return "Base Game"
        case .FANGAME: return "Fangame"
        case .ROM_HACK: return "ROM Hack"
        case .MOD: return "Mod"
        case .DLC: return "DLC"
        case .EXPANSION: return "Expansion"
        }
    }

    var shortName: String {
        switch self {
        case .BASE_GAME: return "Base"
        case .FANGAME: return "Fangame"
        case .ROM_HACK: return "ROM Hack"
        case .MOD: return "Mod"
        case .DLC: return "DLC"
        case .EXPANSION: return "Expansion"
        }
    }
}

// MARK: - Game Version Models

// Admin Achievement Set
enum AchievementSetType: String, Codable, CaseIterable {
    case OFFICIAL
    case COMPLETIONIST
    case CUSTOM

    var displayName: String {
        switch self {
        case .OFFICIAL: return "Official"
        case .COMPLETIONIST: return "Completionist"
        case .CUSTOM: return "Custom"
        }
    }
}

enum AchievementSetVisibility: String, Codable, CaseIterable {
    case PUBLIC
    case PRIVATE

    var displayName: String {
        switch self {
        case .PUBLIC: return "Public"
        case .PRIVATE: return "Private"
        }
    }
}

// MARK: - User-Facing Bundle List

// Note: BundleDetail reuses Bundle from admin models with isOwned field

// MARK: - Admin Mutation Responses

struct MutationError: Decodable {
    let code: String
    let message: String
    let field: String?
}

// MARK: - Global Search

enum SearchResultType: String, Codable {
    case GAME
    case RELEASE
    case DLC
    case PRODUCT
}

struct GlobalSearchItem: Identifiable, Decodable {
    let id: String
    let type: SearchResultType
    let title: String
    let coverUrl: String?
    let subtitle: String?
    /// The game a GAME, RELEASE or DLC hit belongs to
    let gameSlug: String?
    let platformSlugs: [String]?
    let releaseYear: Int?

    var typeLabel: String? {
        switch type {
        case .GAME: return nil
        case .RELEASE: return "Edition"
        case .DLC: return "DLC"
        case .PRODUCT: return "Product"
        }
    }

    /// Where a hit opens. A GAME or RELEASE hit with no slug has nowhere to go.
    var route: Route? {
        switch type {
        case .GAME: return gameSlug.map { .game(slug: $0) }
        case .RELEASE: return gameSlug.map { .game(slug: $0, releaseId: id) }
        case .DLC: return .dlc(id: id)
        case .PRODUCT: return .product(id: id)
        }
    }
}

struct GlobalSearchResults: Decodable {
    let items: [GlobalSearchItem]
    let totalCount: Int

    static let empty = GlobalSearchResults(items: [], totalCount: 0)
}

struct GlobalSearchResponse: Decodable {
    let globalSearch: GlobalSearchResults?
}

// MARK: - Sell List Models

enum ItemCondition: String, Codable, CaseIterable {
    case MINT
    case NEAR_MINT
    case VERY_GOOD
    case GOOD
    case FAIR
    case POOR

    var displayName: String {
        switch self {
        case .MINT: return "Mint"
        case .NEAR_MINT: return "Near Mint"
        case .VERY_GOOD: return "Very Good"
        case .GOOD: return "Good"
        case .FAIR: return "Fair"
        case .POOR: return "Poor"
        }
    }

    var shortName: String {
        switch self {
        case .MINT: return "M"
        case .NEAR_MINT: return "NM"
        case .VERY_GOOD: return "VG"
        case .GOOD: return "G"
        case .FAIR: return "F"
        case .POOR: return "P"
        }
    }

    var color: String {
        switch self {
        case .MINT: return "green"
        case .NEAR_MINT: return "teal"
        case .VERY_GOOD: return "blue"
        case .GOOD: return "orange"
        case .FAIR: return "red"
        case .POOR: return "gray"
        }
    }
}

enum SellListItemStatus: String, Codable, CaseIterable {
    case ACTIVE
    case SOLD
    case REMOVED

    var displayName: String {
        switch self {
        case .ACTIVE: return "For Sale"
        case .SOLD: return "Sold"
        case .REMOVED: return "Removed"
        }
    }
}

enum SellListSortOption: String, CaseIterable, Identifiable, SortOptionProtocol {
    case dateAddedDesc = "ADDED_AT_DESC"
    case dateAddedAsc = "ADDED_AT_ASC"
    case priceDesc = "PRICE_DESC"
    case priceAsc = "PRICE_ASC"
    case conditionDesc = "CONDITION_DESC"
    case conditionAsc = "CONDITION_ASC"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dateAddedDesc: return "Date added (newest)"
        case .dateAddedAsc: return "Date added (oldest)"
        case .priceDesc: return "Price (high to low)"
        case .priceAsc: return "Price (low to high)"
        case .conditionDesc: return "Condition (best)"
        case .conditionAsc: return "Condition (worst)"
        }
    }

    var shortTitle: String {
        switch self {
        case .dateAddedDesc: return "Newest"
        case .dateAddedAsc: return "Oldest"
        case .priceDesc, .priceAsc: return "Price"
        case .conditionDesc, .conditionAsc: return "Condition"
        }
    }
}
