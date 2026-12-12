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

// Reference to base game for derivatives (deprecated, use GameFamilyRef)
struct BaseGameRef: Identifiable, Decodable {
    let id: String
    let title: String
    let coverUrl: String?
    let platform: Platform?
}

// Derivative game (fangame/ROM hack) reference (deprecated, use GameFamilyRef)
struct DerivativeGame: Identifiable, Decodable {
    let id: String
    let title: String
    let coverUrl: String?
    let type: GameType
    let platform: Platform?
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
    let gameTitle: String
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
        case .priorityDesc: return "Priority (High first)"
        case .priorityAsc: return "Priority (Low first)"
        case .dateAddedDesc: return "Date Added (Newest)"
        case .dateAddedAsc: return "Date Added (Oldest)"
        case .priceDesc: return "Price (High to Low)"
        case .priceAsc: return "Price (Low to High)"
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

// MARK: - Library Sort Option

enum LibrarySortOption: String, CaseIterable, Identifiable, SortOptionProtocol {
    case titleAsc = "TITLE_ASC"
    case titleDesc = "TITLE_DESC"
    case statusAsc = "STATUS_ASC"
    case statusDesc = "STATUS_DESC"
    case dateAddedDesc = "ADDED_AT_DESC"
    case dateAddedAsc = "ADDED_AT_ASC"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .titleAsc: return "Title (A-Z)"
        case .titleDesc: return "Title (Z-A)"
        case .statusAsc: return "Status (Backlog first)"
        case .statusDesc: return "Status (Completed first)"
        case .dateAddedDesc: return "Date Added (Newest)"
        case .dateAddedAsc: return "Date Added (Oldest)"
        }
    }

    var shortTitle: String {
        switch self {
        case .titleAsc, .titleDesc: return "Title"
        case .statusAsc, .statusDesc: return "Status"
        case .dateAddedDesc: return "Newest"
        case .dateAddedAsc: return "Oldest"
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
        case .dateAddedDesc: return "Date Added (Newest)"
        case .dateAddedAsc: return "Date Added (Oldest)"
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

struct BuylistPlatform: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let slug: String?

    static func == (lhs: BuylistPlatform, rhs: BuylistPlatform) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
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

enum BuylistItemType: String, Codable, CaseIterable {
    case GAME
    case DLC
    case BUNDLE

    var displayName: String {
        switch self {
        case .GAME: return "Game"
        case .DLC: return "DLC"
        case .BUNDLE: return "Bundle"
        }
    }

    var iconName: String {
        switch self {
        case .GAME: return "gamecontroller"
        case .DLC: return "plus.rectangle.on.rectangle"
        case .BUNDLE: return "shippingbox"
        }
    }
}

struct BuylistItem: Codable, Identifiable {
    let id: String
    let gameFamilyId: String?
    let gameId: String?
    let gameVersionId: String?
    let dlcId: String?
    let bundleId: String?
    let priority: BuylistPriority
    let notes: String?
    let estimatedPrice: Double?
    let itemType: BuylistItemType
    let displayTitle: String
    let displayCoverUrl: String?
    let displayPlatform: BuylistPlatform?
    let addedAt: String
    let updatedAt: String
}

struct BuylistStats: Codable {
    let totalItems: Int
    let totalEstimatedCost: Double
    let highPriorityCount: Int
    let mediumPriorityCount: Int
    let lowPriorityCount: Int
    let gameCount: Int
    let dlcCount: Int
    let bundleCount: Int
}

// MARK: - Buylist Responses

struct BuylistResponse: Codable {
    let myBuylist: [BuylistItem]
}

// Lightweight response for queries that only need id and gameId
struct BuylistItemIdResponse: Decodable {
    let myBuylist: [BuylistItemIdOnly]
}

struct BuylistItemIdOnly: Decodable {
    let id: String
    let gameId: String?
}

struct UserBuylistResponse: Decodable {
    let userBuylist: [BuylistItem]
}

struct BuylistStatsResponse: Codable {
    let buylistStats: BuylistStats
}

struct IsInBuylistResponse: Decodable {
    let isInBuylist: Bool
}

struct AddToBuylistResponse: Decodable {
    let addToBuylist: BuylistMutationResult
}

struct RemoveFromBuylistResponse: Decodable {
    let removeFromBuylist: BuylistMutationResult
}

struct UpdateBuylistItemResponse: Decodable {
    let updateBuylistItem: BuylistMutationResult
}

struct MarkAsPurchasedResponse: Decodable {
    let markAsPurchased: BuylistMutationResult
}

struct ConvertBuylistToCollectionResponse: Decodable {
    let convertBuylistToCollection: ConvertBuylistToCollectionResult
}

struct ConvertBuylistToCollectionResult: Decodable {
    let success: Bool
    let collectionItem: CollectionItemRef?
}

struct BuylistMutationResult: Decodable {
    let success: Bool
    let buylistItem: BuylistItemRef?
}

struct BuylistItemRef: Decodable {
    let id: String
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

struct LibraryBundleRef: Codable, Identifiable {
    let id: String
    let name: String
    let coverUrl: String?
}

// MARK: - Play Journal Models

struct PlaySessionGame: Codable, Identifiable {
    let id: String
    let title: String
    let coverUrl: String?
    let platform: Platform?
}

struct PlaySession: Codable, Identifiable {
    let id: String
    let gameId: String
    let game: PlaySessionGame
    let playedOn: String
    let minutes: Int
    let notes: String?

    /// "yyyy-MM-dd" key of the calendar day the session belongs to
    var dayKey: String { String(playedOn.prefix(10)) }
}

struct PlayStats: Codable {
    let totalMinutes: Int
    let sessionCount: Int
    let daysLogged: Int
    let currentStreakDays: Int
    let thisWeekMinutes: Int
}

struct PlayJournalResponse: Codable {
    let myPlaySessions: [PlaySession]
    let myPlayStats: PlayStats
}

struct PlaySessionMutationStatus: Decodable {
    let success: Bool
}

struct LogPlaySessionResponse: Decodable {
    let logPlaySession: PlaySessionMutationStatus
}

struct UpdatePlaySessionResponse: Decodable {
    let updatePlaySession: PlaySessionMutationStatus
}

struct DeletePlaySessionResponse: Decodable {
    let deletePlaySession: PlaySessionMutationStatus
}

/// Formats minutes as "2h 15m" / "45m"
func formatPlayMinutes(_ minutes: Int) -> String {
    let hours = minutes / 60
    let mins = minutes % 60
    if hours > 0 && mins > 0 { return "\(hours)h \(mins)m" }
    if hours > 0 { return "\(hours)h" }
    return "\(mins)m"
}

struct LibraryItem: Codable, Identifiable {
    let id: String
    let gameId: String
    let gameTitle: String
    let gameCoverUrl: String?
    let gameDescription: String?
    let achievementCount: Int
    let platformId: String?
    let platformName: String?
    let platformSlug: String?
    let gameVersionId: String?
    let gameVersionName: String?
    let status: GameStatus
    let bundles: [LibraryBundleRef]?
    let addedAt: String
    let updatedAt: String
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

struct CollectionItem: Codable, Identifiable {
    let id: String
    // Exactly one of game/bundle is set (mirrors the backend model)
    let gameId: String?
    let game: CollectionGame?
    let bundleId: String?
    let bundle: CollectionBundleRef?
    let platform: Platform?
    let gameVersion: GameVersionRef?
    let gameVersionId: String?
    let isDigital: Bool?
    let hasDisc: Bool
    let hasBox: Bool
    let hasManual: Bool
    let hasExtras: Bool
    let isSealed: Bool
    let region: GameRegion
    let notes: String?
    let createdAt: String
    let updatedAt: String

    var isBundle: Bool { bundleId != nil }
    var displayTitle: String { game?.title ?? bundle?.name ?? "Unknown" }
    // The owned version's art wins over the game/bundle default
    var displayCoverUrl: String? { gameVersion?.coverUrl ?? game?.coverUrl ?? bundle?.coverUrl }

    var isComplete: Bool {
        // Digital copies are considered complete by default
        if isDigital == true { return true }
        return hasDisc && hasBox && hasManual
    }

    /// Collector condition derived from the physical components
    var condition: CollectionCondition {
        if isDigital == true { return .digital }
        if isSealed { return .sealed }
        if hasDisc && hasBox && hasManual { return .cib }
        if hasDisc && !hasBox && !hasManual { return .loose }
        if hasDisc && hasBox { return .noManual }
        if hasDisc && hasManual { return .noBox }
        if hasBox || hasManual { return .noGame }
        return .unspecified
    }
}

/// Collector terms for a physical copy's completeness
enum CollectionCondition {
    case digital
    case sealed
    case cib
    case loose
    case noManual
    case noBox
    case noGame
    case unspecified

    /// Short tag shown on collection items; nil when nothing is recorded
    var label: String? {
        switch self {
        case .digital: return "Digital"
        case .sealed: return "Sealed"
        case .cib: return "CIB"
        case .loose: return "Loose"
        case .noManual: return "No Manual"
        case .noBox: return "No Box"
        case .noGame: return "No Game"
        case .unspecified: return nil
        }
    }
}

struct CollectionGame: Codable {
    let id: String
    let title: String
    let coverUrl: String?
}

struct CollectionBundleRef: Codable {
    let id: String
    let name: String
    let coverUrl: String?
    let gameFamilies: [BundleGameFamily]?
}

struct CollectionStats: Codable {
    let totalItems: Int
    let sealedCount: Int
    let completeCount: Int
    let byRegion: [RegionCount]
}

struct RegionCount: Codable {
    let region: GameRegion
    let count: Int
}

// MARK: - Game Progress Models

struct GameProgress: Codable, Identifiable {
    let gameFamilyId: String
    let gameTitle: String
    let gameCoverUrl: String?
    let earnedCount: Int
    let totalCount: Int
    let percentComplete: Float
    let hasTrophy: Bool
    let trophyEarnedAt: String?
    let lastActivityAt: String?

    var id: String { gameFamilyId }
}

struct GameListResponse: Decodable {
    let games: GameConnection
}

struct GameConnection: Decodable {
    let edges: [GameEdge]
}

struct GameEdge: Decodable {
    let node: GameSummary
}

// MARK: - Paginated Games Response

struct GamesPageResponse: Decodable {
    let gamesPage: GamesPage
    /// Only requested with the first page - see GameListViewModel.fetchGames
    let gameFamiliesPage: GameFamiliesCount?
}

struct GameFamiliesCount: Decodable {
    let totalCount: Int
}

struct GamesPage: Decodable {
    let items: [GameSummary]
    let totalCount: Int
    let page: Int
    let pageSize: Int
    let totalPages: Int
}

// MARK: - Games By Title Response

struct GamesByTitleResponse: Decodable {
    let gamesByTitle: [GameSummary]
}

// MARK: - Game Group (for consolidated display - maps to GameFamily concept)

struct GameGroup: Identifiable {
    let gameFamilyId: String?
    let title: String
    let slug: String
    let games: [GameSummary]
    let platforms: [Platform]
    let coverUrl: String?
    let totalAchievementCount: Int
    let totalTrophyCount: Int

    var id: String { gameFamilyId ?? slug }

    var isSingleGame: Bool { games.count == 1 }
}

struct PlatformsResponse: Decodable {
    let platforms: [Platform]
}

struct GameDetailResponse: Codable {
    let game: GameDetail?
}

// MARK: - GameFamily Responses

struct GameFamilyResponse: Decodable {
    let gameFamily: GameFamily?
}

struct GameFamilyBySlugResponse: Decodable {
    let gameFamilyBySlug: GameFamily?
}

struct GameFamiliesPageResponse: Decodable {
    let gameFamiliesPage: GameFamiliesPage
}

struct GameFamiliesPage: Decodable {
    let items: [GameFamily]
    let totalCount: Int
    let page: Int
    let pageSize: Int
    let totalPages: Int
}

struct UserStats: Decodable {
    let totalTrophies: Int
    let totalAchievements: Int
    let totalGamesPlayed: Int
}

struct StatsResponse: Decodable {
    let myStats: UserStats?
}

struct SimpleMutationResponse: Decodable {
    let markAchievementComplete: MutationResult?
    let unmarkAchievementComplete: MutationResult?
}

struct MutationResult: Decodable {
    let success: Bool
    let error: MutationError?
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

// MARK: - Game Progress Response

struct GameProgressResponse: Decodable {
    let myGameProgress: [GameProgress]
}

// MARK: - Library Responses

struct LibraryResponse: Codable {
    let myGamesByStatus: [LibraryItem]
}

struct GameStatusInfo: Decodable {
    let status: GameStatus
    let platformId: String?
    let gameVersionId: String?
}

struct GameStatusResponse: Decodable {
    let getGameStatus: GameStatusInfo?
}

struct SetGameStatusResponse: Decodable {
    let setGameStatus: SetGameStatusResult
}

struct SetGameStatusResult: Decodable {
    let success: Bool
    let status: GameStatus?
    let platformId: String?
    let gameVersionId: String?
}

struct ClearGameStatusResponse: Decodable {
    let clearGameStatus: ClearStatusResult
}

struct ClearStatusResult: Decodable {
    let success: Bool
}

// MARK: - Collection Responses

struct CollectionResponse: Decodable {
    let myCollection: [CollectionItem]
}

struct CollectionForGameResponse: Codable {
    let myCollectionForGame: [CollectionItem]
}

struct CollectionStatsResponse: Decodable {
    let collectionStats: CollectionStats
}

struct AddToCollectionResponse: Decodable {
    let addToCollection: CollectionMutationResult
}

struct UpdateCollectionItemResponse: Decodable {
    let updateCollectionItem: CollectionMutationResult
}

struct RemoveFromCollectionResponse: Decodable {
    let removeFromCollection: RemoveFromCollectionResult
}

struct CollectionMutationResult: Decodable {
    let success: Bool
    let collectionItem: CollectionItemRef?
}

struct CollectionItemRef: Decodable {
    let id: String
}

struct RemoveFromCollectionResult: Decodable {
    let success: Bool
}

// MARK: - User Profile Models

struct PublicUser: Codable, Identifiable {
    let id: String
    let name: String?
    let achievementCount: Int
    let trophyCount: Int
    let gamesWithAchievementsCount: Int
    let stats: UserProfileStats?
}

struct UserProfileStats: Codable {
    let goldCount: Int
    let silverCount: Int
    let bronzeCount: Int
    let completionRate: Float
}

struct PublicUserResponse: Decodable {
    let user: PublicUser?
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

struct AdminUser: Identifiable, Decodable {
    let id: String
    let email: String
    let name: String?
    let role: UserRole
}

struct AdminUsersResponse: Decodable {
    let users: AdminUsersConnection
}

struct AdminUsersConnection: Decodable {
    let edges: [AdminUserEdge]
}

struct AdminUserEdge: Decodable {
    let node: AdminUser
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

struct AdminPlatformsResponse: Decodable {
    let platforms: [AdminPlatform]
}

// Platform Release Mutation Responses
struct CreatePlatformReleaseResponse: Decodable {
    let createPlatformRelease: PlatformReleaseMutationResult
}

struct UpdatePlatformReleaseResponse: Decodable {
    let updatePlatformRelease: PlatformReleaseMutationResult
}

struct DeletePlatformReleaseResponse: Decodable {
    let deletePlatformRelease: PlatformReleaseMutationResult
}

struct PlatformReleaseMutationResult: Decodable {
    let success: Bool
    let release: PlatformReleaseRef?
}

struct PlatformReleaseRef: Decodable {
    let id: String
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

struct DLCGame: Decodable {
    let id: String
    let title: String
}

struct DLCRef: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String
    let type: DLCType
}

struct DLCsResponse: Decodable {
    let dlcs: [DLC]
}

struct DLCResponse: Decodable {
    let dlc: DLC?
}

// MARK: - DLC Detail (for DLCDetailView)

struct DLCDetail: Identifiable, Decodable {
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
    let gameFamily: GameFamilyRef?
    let platforms: [Platform]?
    let achievementSets: [AchievementSet]?
    let bundles: [DLCBundleRef]?
}

extension DLCDetail {
    func replacingAchievement(_ updatedAchievement: Achievement) -> DLCDetail {
        DLCDetail(
            id: id,
            name: name,
            slug: slug,
            type: type,
            description: description,
            coverUrl: coverUrl,
            effectiveCoverUrl: effectiveCoverUrl,
            releaseDate: releaseDate,
            price: price,
            isOwned: isOwned,
            gameFamily: gameFamily,
            platforms: platforms,
            achievementSets: achievementSets?.map { $0.replacingAchievement(updatedAchievement) },
            bundles: bundles
        )
    }
}

struct DLCBundleRef: Identifiable, Decodable {
    let id: String
    let name: String
    let type: BundleType
    let coverUrl: String?
}

struct DLCDetailResponse: Decodable {
    let dlc: DLCDetail?
}

struct CreateDLCResponse: Decodable {
    let createDLC: DLCMutationResult
}

struct UpdateDLCResponse: Decodable {
    let updateDLC: DLCMutationResult
}

struct DeleteDLCResponse: Decodable {
    let deleteDLC: DeleteDLCResult
}

struct BulkDeleteDLCsResponse: Decodable {
    let bulkDeleteDLCs: BulkDeleteResult
}

struct DLCMutationResult: Decodable {
    let success: Bool
    let dlc: DLC?
}

struct DeleteDLCResult: Decodable {
    let success: Bool
    let deletedId: String?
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

struct AppBundle: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String
    let type: BundleType
    let description: String?
    let coverUrl: String?
    let releaseDate: String?
    let price: Double?
    let platforms: [Platform]
    let platformCount: Int
    let gameFamilyCount: Int
    let dlcCount: Int
    let gameFamilies: [BundleGameFamily]?
    let dlcs: [BundleDLC]?
    let isOwned: Bool?
    let ownedPlatforms: [Platform]?
}

struct BundleGameFamily: Identifiable, Codable {
    let id: String
    let title: String
    let coverUrl: String?
}

struct BundleDLC: Identifiable, Codable {
    let id: String
    let name: String
    let slug: String?
    let type: DLCType?
    let coverUrl: String?
    let gameFamily: BundleGameFamily?
}

struct BundlesResponse: Decodable {
    let bundles: [AppBundle]
}

struct BundleResponse: Codable {
    let bundle: AppBundle?
}

struct CreateBundleResponse: Decodable {
    let createBundle: BundleMutationResult
}

struct UpdateBundleResponse: Decodable {
    let updateBundle: BundleMutationResult
}

struct DeleteBundleResponse: Decodable {
    let deleteBundle: DeleteBundleResult
}

struct BulkDeleteBundlesResponse: Decodable {
    let bulkDeleteBundles: BulkDeleteResult
}

struct BundleMutationResult: Decodable {
    let success: Bool
    let bundle: AppBundle?
}

struct DeleteBundleResult: Decodable {
    let success: Bool
    let deletedId: String?
}

struct AllDLCsResponse: Decodable {
    let allDlcs: [DLCPickerItem]
}

// Simplified type for DLC picker
struct DLCPickerItem: Identifiable, Decodable {
    let id: String
    let name: String
    let type: DLCType
    let coverUrl: String?
    let gameFamily: BundleGameFamily?
}

struct AddGameFamilyToBundleResponse: Decodable {
    let addGameFamilyToBundle: SimpleMutationResult
}

struct RemoveGameFamilyFromBundleResponse: Decodable {
    let removeGameFamilyFromBundle: SimpleMutationResult
}

struct AddDLCToBundleResponse: Decodable {
    let addDLCToBundle: SimpleMutationResult
}

struct RemoveDLCFromBundleResponse: Decodable {
    let removeDLCFromBundle: SimpleMutationResult
}

struct SimpleMutationResult: Decodable {
    let success: Bool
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

struct GameVersionsResponse: Decodable {
    let gameVersions: [GameVersion]
}

struct GameVersionResponse: Decodable {
    let gameVersion: GameVersion?
}

struct CreateGameVersionResponse: Decodable {
    let createGameVersion: GameVersionMutationResult
}

struct UpdateGameVersionResponse: Decodable {
    let updateGameVersion: GameVersionMutationResult
}

struct DeleteGameVersionResponse: Decodable {
    let deleteGameVersion: DeleteGameVersionResult
}

struct SetDefaultVersionResponse: Decodable {
    let setDefaultVersion: GameVersionMutationResult
}

struct BulkDeleteGameVersionsResponse: Decodable {
    let bulkDeleteGameVersions: BulkDeleteResult
}

struct GameVersionMutationResult: Decodable {
    let success: Bool
    let gameVersion: GameVersion?
}

struct DeleteGameVersionResult: Decodable {
    let success: Bool
    let deletedId: String?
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

struct AdminGamesResponse: Decodable {
    let games: AdminGamesConnection
}

struct AdminGamesConnection: Decodable {
    let edges: [AdminGameEdge]
    let pageInfo: PageInfo?
    let totalCount: Int?
}

struct AdminGameEdge: Decodable {
    let node: AdminGame
}

// Admin games with offset pagination
struct AdminGamesPageResponse: Decodable {
    let adminGames: AdminGamesPage
}

struct AdminGamesPage: Decodable {
    let items: [AdminGameItem]
    let totalCount: Int
    let page: Int
    let pageSize: Int
    let totalPages: Int
}

struct AdminGameResponse: Decodable {
    let adminGame: AdminGameItem?
}

// Response type for fetching a single game for editing
struct GameForEditResponse: Decodable {
    let game: GameForEdit?
}

struct GameForEdit: Decodable {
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
}

struct AdminGameItem: Identifiable, Decodable {
    let id: String
    let gameFamilyId: String?
    let title: String
    let description: String?
    let coverUrl: String?
    let platformCoverUrl: String?
    let platformDescription: String?
    let type: GameType?
    let baseGameFamilyId: String?       // First base game family
    let baseGameFamilyIds: [String]?    // All base game family IDs
    let baseGameFamilies: [GameFamilyRef]? // Full base game family data for display
    let platformId: String?
    let platformName: String?
    let platformSlug: String?
    let achievementSetCount: Int

    var isDerivative: Bool {
        type == .FANGAME || type == .ROM_HACK || type == .MOD || type == .DLC || type == .EXPANSION
    }

    var hasBaseGameFamilies: Bool {
        if let baseGameFamilyIds = baseGameFamilyIds, !baseGameFamilyIds.isEmpty {
            return true
        }
        return baseGameFamilyId != nil
    }

    // Memberwise initializer for creating instances programmatically
    init(
        id: String,
        gameFamilyId: String?,
        title: String,
        description: String?,
        coverUrl: String?,
        platformCoverUrl: String? = nil,
        platformDescription: String? = nil,
        type: GameType?,
        baseGameFamilyId: String?,
        baseGameFamilyIds: [String]?,
        baseGameFamilies: [GameFamilyRef]? = nil,
        platformId: String?,
        platformName: String?,
        platformSlug: String?,
        achievementSetCount: Int
    ) {
        self.id = id
        self.gameFamilyId = gameFamilyId
        self.title = title
        self.description = description
        self.coverUrl = coverUrl
        self.platformCoverUrl = platformCoverUrl
        self.platformDescription = platformDescription
        self.type = type
        self.baseGameFamilyId = baseGameFamilyId
        self.baseGameFamilyIds = baseGameFamilyIds
        self.baseGameFamilies = baseGameFamilies
        self.platformId = platformId
        self.platformName = platformName
        self.platformSlug = platformSlug
        self.achievementSetCount = achievementSetCount
    }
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

struct AdminAchievementSet: Identifiable, Decodable {
    let id: String
    let title: String
    let type: String
    let visibility: String
    let gameFamilyId: String?
    let gameFamily: AdminSetGameFamily?
    let gameVersionId: String?
    let gameVersion: GameVersionRef?
    let dlcId: String?
    let dlc: DLCRef?
    let achievementCount: Int?

    var typeEnum: AchievementSetType {
        AchievementSetType(rawValue: type) ?? .OFFICIAL
    }

    var visibilityEnum: AchievementSetVisibility {
        AchievementSetVisibility(rawValue: visibility) ?? .PUBLIC
    }
}

struct GameVersionRef: Codable {
    let id: String
    let name: String
    let coverUrl: String?
}

struct AdminSetGame: Decodable {
    let id: String
    let title: String
}

struct AdminSetGameFamily: Decodable {
    let id: String
    let title: String
    let slug: String?
}

struct AdminAchievementSetsResponse: Decodable {
    let achievementSets: [AdminAchievementSet]
}

// Admin Achievement
struct AdminAchievement: Identifiable, Decodable {
    let id: String
    let title: String
    let description: String?
    let iconUrl: String?
    let tier: AchievementTier?
    let achievementSetId: String
}

struct AdminAchievementsResponse: Decodable {
    let achievementSet: AdminAchievementSetWithAchievements?
}

struct AdminAchievementSetWithAchievements: Decodable {
    let id: String
    let title: String
    let achievements: [AdminAchievement]
}

// MARK: - User-Facing Bundle List

struct BundleListItem: Identifiable, Decodable {
    let id: String
    let name: String
    let slug: String
    let type: BundleType
    let description: String?
    let coverUrl: String?
    let platforms: [Platform]
    let platformCount: Int
    let gameFamilyCount: Int
    let dlcCount: Int
    let gameFamilies: [BundleGameFamily]?
}

struct BundlesListResponse: Decodable {
    let bundles: [BundleListItem]
}

// Note: BundleDetail reuses Bundle from admin models with isOwned field

// MARK: - Bundle Ownership Responses

struct BundleOwnershipMutationResponse: Decodable {
    let addBundleToOwned: BundleOwnershipResult?
    let removeBundleFromOwned: BundleOwnershipResult?
}

struct BundleOwnershipResult: Decodable {
    let success: Bool
}

// MARK: - DLC Ownership Responses

struct DLCOwnershipMutationResponse: Decodable {
    let addDLCToOwned: DLCOwnershipResult?
    let removeDLCFromOwned: DLCOwnershipResult?
}

struct DLCOwnershipResult: Decodable {
    let success: Bool
}

// MARK: - Admin Mutation Responses

struct CreatePlatformResponse: Decodable {
    let createPlatform: CreatePlatformResult
}

struct CreatePlatformResult: Decodable {
    let success: Bool
    let platform: AdminPlatform?
}

struct UpdatePlatformResponse: Decodable {
    let updatePlatform: UpdatePlatformResult
}

struct UpdatePlatformResult: Decodable {
    let success: Bool
    let platform: AdminPlatform?
}

struct DeletePlatformResponse: Decodable {
    let deletePlatform: DeleteResult
}

struct DeleteResult: Decodable {
    let success: Bool
}

struct CreateGameResponse: Decodable {
    let createGame: CreateGameResult
}

struct CreateGameResult: Decodable {
    let success: Bool
    let error: MutationError?
    let game: GameIdRef?
}

struct CreateGameFamilyResponse: Decodable {
    let createGameFamily: CreateGameFamilyResult
}

struct CreateGameFamilyResult: Decodable {
    let success: Bool
    let gameFamilyId: String?
    let error: MutationError?
}

struct ImportGameFamilyFromIGDBUrlResponse: Decodable {
    let importGameFamilyFromIGDBUrl: CreateGameFamilyResult
}

struct AddPlatformToGameFamilyResponse: Decodable {
    let addPlatformToGameFamily: AddPlatformToGameFamilyResult
}

struct AddPlatformToGameFamilyResult: Decodable {
    let success: Bool
    let error: MutationError?
    let game: GameIdRef?
}

struct UpdateGameResponse: Decodable {
    let updateGame: UpdateGameResult
}

struct UpdateGameResult: Decodable {
    let success: Bool
    let error: MutationError?
    let game: GameIdRef?
}

// Simple ref for mutation responses that only return id
struct GameIdRef: Decodable {
    let id: String
}

struct MutationError: Decodable {
    let code: String
    let message: String
    let field: String?
}

struct DeleteGameResponse: Decodable {
    let deleteGame: DeleteResult
}

struct CreateAchievementSetResponse: Decodable {
    let createAchievementSet: CreateSetResult
}

struct CreateSetResult: Decodable {
    let success: Bool
    let achievementSet: AdminAchievementSet?
}

struct UpdateAchievementSetResponse: Decodable {
    let updateAchievementSet: UpdateSetResult
}

struct UpdateSetResult: Decodable {
    let success: Bool
    let achievementSet: AdminAchievementSet?
}

struct DeleteAchievementSetResponse: Decodable {
    let deleteAchievementSet: DeleteResult
}

struct CreateAchievementResponse: Decodable {
    let createAchievement: CreateAchievementResult
}

struct CreateAchievementResult: Decodable {
    let success: Bool
    let achievement: AdminAchievement?
}

struct UpdateAchievementResponse: Decodable {
    let updateAchievement: UpdateAchievementResult
}

struct UpdateAchievementResult: Decodable {
    let success: Bool
    let achievement: AdminAchievement?
}

struct DeleteAchievementResponse: Decodable {
    let deleteAchievement: DeleteResult
}

struct BulkCreateAchievementsResponse: Decodable {
    let bulkCreateAchievements: BulkCreateResult
}

struct BulkCreateResult: Decodable {
    let success: Bool
    let createdCount: Int
    let skippedCount: Int
}

struct SetUserRoleResponse: Decodable {
    let setUserRole: SetUserRoleResult
}

struct SetUserRoleResult: Decodable {
    let success: Bool
    let user: AdminUser?
}

// Bulk delete responses
struct BulkDeleteResult: Decodable {
    let success: Bool
    let deletedCount: Int
}

struct BulkDeletePlatformsResponse: Decodable {
    let bulkDeletePlatforms: BulkDeleteResult
}

struct BulkDeleteGamesResponse: Decodable {
    let bulkDeleteGames: BulkDeleteResult
}

struct BulkDeleteAchievementSetsResponse: Decodable {
    let bulkDeleteAchievementSets: BulkDeleteResult
}

struct BulkDeleteAchievementsResponse: Decodable {
    let bulkDeleteAchievements: BulkDeleteResult
}

struct CloneGameResponse: Decodable {
    let cloneGameToPlatform: CloneGameResult
}

struct CloneGameResult: Decodable {
    let success: Bool
    let game: ClonedGameRef?
    let error: MutationError?
}

struct ClonedGameRef: Decodable {
    let id: String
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
        case .dateAddedDesc: return "Date Added (Newest)"
        case .dateAddedAsc: return "Date Added (Oldest)"
        case .priceDesc: return "Price (High to Low)"
        case .priceAsc: return "Price (Low to High)"
        case .conditionDesc: return "Condition (Best)"
        case .conditionAsc: return "Condition (Worst)"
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

struct SellListPlatform: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let slug: String?

    static func == (lhs: SellListPlatform, rhs: SellListPlatform) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct SellListItem: Codable, Identifiable {
    let id: String
    let collectionItemId: String
    let askingPrice: Double?
    let condition: ItemCondition
    let conditionNotes: String?
    let listingUrl: String?
    let notes: String?
    let status: SellListItemStatus
    let salePrice: Double?
    let soldAt: String?
    let displayTitle: String
    let displayCoverUrl: String?
    let displayPlatform: SellListPlatform?
    let addedAt: String
    let updatedAt: String
}

struct SellListStats: Codable {
    let activeCount: Int
    let soldCount: Int
    let totalAskingValue: Double
    let totalSoldValue: Double
}

// MARK: - Sell List Responses

struct SellListResponse: Codable {
    let mySellList: [SellListItem]
}

struct SellListStatsResponse: Codable {
    let sellListStats: SellListStats
}

struct SellHistoryResponse: Decodable {
    let mySellHistory: [SellListItem]
}

struct IsInSellListResponse: Decodable {
    let isInSellList: Bool
}

struct AddToSellListResponse: Decodable {
    let addToSellList: SellListMutationResult
}

struct UpdateSellListItemResponse: Decodable {
    let updateSellListItem: SellListMutationResult
}

struct RemoveFromSellListResponse: Decodable {
    let removeFromSellList: SellListMutationResult
}

struct MarkAsSoldResponse: Decodable {
    let markAsSold: SellListMutationResult
}

struct MarkAsSoldAndRemoveFromCollectionResponse: Decodable {
    let markAsSoldAndRemoveFromCollection: SellListMutationResult
}

struct SellListMutationResult: Decodable {
    let success: Bool
    let sellListItem: SellListItemRef?
}

struct SellListItemRef: Decodable {
    let id: String
}
