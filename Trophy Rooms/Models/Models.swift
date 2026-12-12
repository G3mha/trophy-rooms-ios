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

// MARK: - GameFamily Models

/// Canonical representation of a game across all platforms
struct GameFamily: Identifiable, Decodable, Equatable {
    let id: String
    let title: String
    let slug: String
    let description: String?
    let coverUrl: String?
    let type: GameType?
    let developer: String?
    let publisher: String?
    let genre: String?
    let esrbRating: String?
    let screenshots: [String]?
    let releaseDate: String?
    let games: [GamePlatformInstance]?
    let gameCount: Int?
    let platforms: [Platform]?
    let achievementSets: [AchievementSet]?
    let totalAchievementCount: Int?
    let totalTrophyCount: Int?
    let dlcs: [GameDLC]?
    let dlcCount: Int?
    let baseGameFamilies: [GameFamilyRef]?
    let derivedGameFamilies: [GameFamilyRef]?

    static func == (lhs: GameFamily, rhs: GameFamily) -> Bool {
        lhs.id == rhs.id
    }

    var isDerivative: Bool {
        type == .FANGAME || type == .ROM_HACK || type == .MOD || type == .DLC || type == .EXPANSION
    }

    var hasBaseGameFamilies: Bool {
        guard let baseGameFamilies = baseGameFamilies else { return false }
        return !baseGameFamilies.isEmpty
    }
}

/// Reference to a GameFamily (for self-referencing relations)
struct GameFamilyRef: Identifiable, Codable {
    let id: String
    let title: String
    let slug: String
    let coverUrl: String?
    let type: GameType?
}

/// A platform-specific instance of a game
struct GamePlatformInstance: Identifiable, Decodable {
    let id: String
    let gameFamilyId: String
    let platform: Platform?
    let platformId: String?
    let releaseDate: String?
    let coverUrl: String?  // Platform-specific override
    let trophyCount: Int?
}

// MARK: - Game Models

struct GameSummary: Identifiable, Decodable, Equatable {
    let id: String
    let title: String
    let description: String?
    let coverUrl: String?
    let type: GameType?
    let gameFamilyId: String?
    let baseGameFamilyId: String?       // First base game family
    let baseGameFamilyIds: [String]?    // All base game family IDs
    let platform: Platform?
    let achievementSetCount: Int
    let achievementCount: Int
    let trophyCount: Int

    // Memberwise initializer for programmatic creation
    init(
        id: String,
        title: String,
        description: String? = nil,
        coverUrl: String? = nil,
        type: GameType? = nil,
        gameFamilyId: String? = nil,
        baseGameFamilyId: String? = nil,
        baseGameFamilyIds: [String]? = nil,
        platform: Platform? = nil,
        achievementSetCount: Int = 0,
        achievementCount: Int = 0,
        trophyCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.coverUrl = coverUrl
        self.type = type
        self.gameFamilyId = gameFamilyId
        self.baseGameFamilyId = baseGameFamilyId
        self.baseGameFamilyIds = baseGameFamilyIds
        self.platform = platform
        self.achievementSetCount = achievementSetCount
        self.achievementCount = achievementCount
        self.trophyCount = trophyCount
    }

    static func == (lhs: GameSummary, rhs: GameSummary) -> Bool {
        lhs.id == rhs.id
    }

    var isDerivative: Bool {
        type == .FANGAME || type == .ROM_HACK || type == .MOD || type == .DLC || type == .EXPANSION
    }

    var hasBaseGameFamilies: Bool {
        if let baseGameFamilyIds = baseGameFamilyIds, !baseGameFamilyIds.isEmpty {
            return true
        }
        return baseGameFamilyId != nil
    }
}

// What decides a set's role on a game or DLC screen
protocol TrophyRoleSet {
    var type: String { get }
    var visibility: String { get }
    var countsTowardTrophy: Bool? { get }
}

extension TrophyRoleSet {
    // The rule the backend awards the trophy by (trophyEligibleSetWhere)
    var gatesTrophy: Bool {
        countsTowardTrophy != false && (type != "CUSTOM" || visibility == "PUBLIC")
    }

    // A personal checklist only its creator can see
    var isPrivateCustom: Bool {
        type == "CUSTOM" && visibility != "PUBLIC"
    }
}

struct AchievementSet: Identifiable, Codable, TrophyRoleSet {
    let id: String
    let title: String
    let type: String
    let visibility: String
    // Optional because only the game detail query asks for it
    let countsTowardTrophy: Bool?
    let gameFamilyId: String?
    let createdByUserId: String?
    let gameVersionId: String?
    let gameVersion: GameVersionRef?
    let dlcId: String?
    let dlc: DLCRef?
    let achievements: [Achievement]
}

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

extension Achievement {
    func withCompletionState(_ isCompleted: Bool) -> Achievement {
        Achievement(
            id: id,
            title: title,
            description: description,
            iconUrl: iconUrl,
            tier: tier,
            isCompleted: isCompleted,
            earnedPercent: earnedPercent,
            achievementSetId: achievementSetId
        )
    }
}

struct GameDetail: Identifiable, Codable {
    let id: String
    let gameFamilyId: String?
    let gameFamily: GameFamilyRef?
    let title: String
    let description: String?
    let coverUrl: String?
    let type: GameType?
    let baseGameFamilies: [GameFamilyRef]?
    let derivedGameFamilies: [GameFamilyRef]?
    let derivedGameFamilyCount: Int?
    let trophyCount: Int
    let releaseDate: String?
    let developer: String?
    let publisher: String?
    let genre: String?
    let esrbRating: String?
    let screenshots: [String]?
    let platform: Platform?
    let achievementSets: [AchievementSet]
    let versions: [GameVersion]?
    let versionCount: Int?
    let defaultVersion: GameVersion?
    let dlcs: [GameDLC]?
    let dlcCount: Int?
    let bundles: [GameBundle]?

    var isDerivative: Bool {
        type == .FANGAME || type == .ROM_HACK || type == .MOD || type == .DLC || type == .EXPANSION
    }

    var hasBaseGameFamilies: Bool {
        guard let baseGameFamilies = baseGameFamilies else { return false }
        return !baseGameFamilies.isEmpty
    }
}

extension AchievementSet {
    func replacingAchievement(_ updatedAchievement: Achievement) -> AchievementSet {
        AchievementSet(
            id: id,
            title: title,
            type: type,
            visibility: visibility,
            countsTowardTrophy: countsTowardTrophy,
            gameFamilyId: gameFamilyId,
            createdByUserId: createdByUserId,
            gameVersionId: gameVersionId,
            gameVersion: gameVersion,
            dlcId: dlcId,
            dlc: dlc,
            achievements: achievements.map { achievement in
                achievement.id == updatedAchievement.id ? updatedAchievement : achievement
            }
        )
    }
}

extension GameDetail {
    func replacingAchievement(_ updatedAchievement: Achievement) -> GameDetail {
        GameDetail(
            id: id,
            gameFamilyId: gameFamilyId,
            gameFamily: gameFamily,
            title: title,
            description: description,
            coverUrl: coverUrl,
            type: type,
            baseGameFamilies: baseGameFamilies,
            derivedGameFamilies: derivedGameFamilies,
            derivedGameFamilyCount: derivedGameFamilyCount,
            trophyCount: trophyCount,
            releaseDate: releaseDate,
            developer: developer,
            publisher: publisher,
            genre: genre,
            esrbRating: esrbRating,
            screenshots: screenshots,
            platform: platform,
            achievementSets: achievementSets.map { set in
                set.id == updatedAchievement.achievementSetId ? set.replacingAchievement(updatedAchievement) : set
            },
            versions: versions,
            versionCount: versionCount,
            defaultVersion: defaultVersion,
            dlcs: dlcs,
            dlcCount: dlcCount,
            bundles: bundles
        )
    }
}

// MARK: - User-Facing DLC

struct GameDLC: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String
    let type: DLCType
    let description: String?
    let coverUrl: String?
    let effectiveCoverUrl: String?
    let releaseDate: String?
    let price: Double?
    let isOwned: Bool?
    let achievementSetCount: Int?
}

// MARK: - User-Facing Bundle

struct GameBundle: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String
    let type: BundleType
    let description: String?
    let coverUrl: String?
    let gameFamilyCount: Int
    let dlcCount: Int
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

// MARK: - Buylist Responses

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

// MARK: - Paginated Games Response

// MARK: - Games By Title Response

// MARK: - Game Group (for consolidated display - maps to GameFamily concept)

struct PlatformsResponse: Decodable {
    let platforms: [Platform]
}

// MARK: - GameFamily Responses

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

// MARK: - Library Responses

// MARK: - Collection Responses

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
}

struct CurrentUserResponse: Decodable {
    let me: CurrentUser?
}

// Admin Platform (same as Platform but explicit for admin context)
struct AdminPlatform: Identifiable, Decodable {
    let id: String
    let name: String
    let slug: String
    let description: String?
    let consolePictureUrl: String?
    let promotionalPictures: [String]?
    let releases: [PlatformRelease]?
}

struct PlatformRelease: Identifiable, Decodable {
    let id: String
    let region: String
    let releaseDate: String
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

struct DLC: Identifiable, Decodable {
    let id: String
    let name: String
    let slug: String
    let type: DLCType
    let description: String?
    let coverUrl: String?
    let effectiveCoverUrl: String?
    let releaseDate: String?
    let price: Double?
    let gameFamilyId: String
    let gameFamily: GameFamilyRef?
    let platforms: [Platform]?
    let achievementSetCount: Int?
}

struct DLCRef: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String
    let type: DLCType
}

struct DLCResponse: Decodable {
    let dlc: DLC?
}

// MARK: - Bundle Models

enum BundleType: String, Codable, CaseIterable {
    case BUNDLE
    case SEASON_PASS
    case COLLECTION
    case SUBSCRIPTION

    var displayName: String {
        switch self {
        case .BUNDLE: return "Bundle"
        case .SEASON_PASS: return "Season Pass"
        case .COLLECTION: return "Collection"
        case .SUBSCRIPTION: return "Subscription"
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

struct GameVersion: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String?
    let description: String?
    let coverUrl: String?
    let effectiveCoverUrl: String?
    let releaseDate: String?
    let dlcs: [DLCRef]?
    let dlcCount: Int?
    let isDefault: Bool
    let digitalOnly: Bool?
    let games: [GameVersionGame]?
    let gameIds: [String]?
    let achievementSetCount: Int?
}

struct GameVersionGame: Codable {
    let id: String
    let title: String
    let platform: Platform?
}

// Admin Game
struct AdminGame: Identifiable, Decodable {
    let id: String
    let gameFamilyId: String?
    let title: String
    let description: String?
    let coverUrl: String?
    let type: GameType?
    let baseGameFamilyId: String?           // First base game family
    let baseGameFamilyIds: [String]?        // All base game family IDs
    let baseGameFamilies: [GameFamilyRef]?  // Full base game family references
    let platform: Platform?
    let achievementSetCount: Int
}

// Pagination
struct PageInfo: Decodable {
    let hasNextPage: Bool
    let hasPreviousPage: Bool?
    let startCursor: String?
    let endCursor: String?
}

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

struct GameVersionRef: Codable {
    let id: String
    let name: String
    let coverUrl: String?
}

// MARK: - User-Facing Bundle List

// Note: BundleDetail reuses Bundle from admin models with isOwned field

// MARK: - Bundle Ownership Responses

// MARK: - DLC Ownership Responses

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
