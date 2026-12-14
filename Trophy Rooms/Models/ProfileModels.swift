import Foundation

/// The lists a user can pin to their profile, ten games each
enum ShowcaseList: String, CaseIterable, Identifiable {
    case allTime = "ALL_TIME"
    case platinums = "PLATINUMS"
    case collection = "COLLECTION"

    static let maxGames = 10

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allTime: return "Favorite games of all time"
        case .platinums: return "Top platinums"
        case .collection: return "Collection favorites"
        }
    }

    /// Shown in the picker when the user has nothing that fits the list
    var emptyCandidatesText: String {
        switch self {
        case .allTime: return "No games match that search."
        case .platinums: return "Earn a Platinum and it can go here."
        case .collection: return "Add games to your collection and they can go here."
        }
    }
}

/// Display order matches the web profile
enum SocialNetwork: String, CaseIterable, Identifiable {
    case psn = "PSN", xbox = "XBOX", nintendo = "NINTENDO", steam = "STEAM", retroAchievements = "RETROACHIEVEMENTS"
    case discord = "DISCORD", twitch = "TWITCH", youtube = "YOUTUBE", x = "X"
    case bluesky = "BLUESKY", instagram = "INSTAGRAM", tiktok = "TIKTOK"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .psn: return "PlayStation Network"
        case .xbox: return "Xbox"
        case .nintendo: return "Nintendo"
        case .steam: return "Steam"
        case .retroAchievements: return "RetroAchievements"
        case .discord: return "Discord"
        case .twitch: return "Twitch"
        case .youtube: return "YouTube"
        case .x: return "X"
        case .bluesky: return "Bluesky"
        case .instagram: return "Instagram"
        case .tiktok: return "TikTok"
        }
    }

    var placeholder: String {
        switch self {
        case .psn: return "PSN ID"
        case .xbox: return "Gamertag"
        case .nintendo: return "SW-1234-5678-9012"
        case .steam: return "Custom URL name"
        case .retroAchievements, .discord, .twitch: return "Username"
        case .bluesky: return "name.bsky.social"
        case .youtube, .x, .instagram, .tiktok: return "@handle"
        }
    }
}

struct ProfileGame: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let slug: String
    let coverUrl: String?
}

/// The games a user may pin to a list, derived the way the backend's
/// showcaseEligibleWhere decides on write: a Platinums game has a trophy of
/// the user's, a Collection game is on a release of a product they have a copy of.
enum ShowcaseCandidates {
    private static func unique(_ games: [GameRef?]) -> [ProfileGame] {
        var seen = Set<String>()
        return games.compactMap { game in
            guard let game, let slug = game.slug, let title = game.title, seen.insert(game.id).inserted else { return nil }
            return ProfileGame(id: game.id, title: title, slug: slug, coverUrl: game.coverUrl)
        }
    }

    /// Newest trophy first, as the API gives them
    static func platinums(trophies: [Trophy]) -> [ProfileGame] {
        unique(trophies.map { $0.release?.edition?.game })
    }

    static func collection(copies: [Copy]) -> [ProfileGame] {
        unique(copies.flatMap { ($0.product?.releases ?? []).map { $0.edition?.game } })
    }
}

struct SocialLink: Decodable, Identifiable {
    let id: String
    let network: String
    let handle: String
    /// Nil for networks with no public profile page (PSN, Xbox, Discord, Nintendo)
    let url: String?

    var label: String { SocialNetwork(rawValue: network)?.label ?? network }
}

/// Bio, picture, handles and pinned games, shared by the public profile and
/// the editor
struct ProfileDetails: Decodable {
    let bio: String?
    let avatarUrl: String?
    let socialLinks: [SocialLink]
    let allTime: [ProfileGame]
    let platinums: [ProfileGame]
    let collection: [ProfileGame]

    /// Selection set to embed in a User query
    static let fields = """
    bio
    avatarUrl
    socialLinks { id network handle url }
    allTime: showcase(list: ALL_TIME) { id title slug coverUrl }
    platinums: showcase(list: PLATINUMS) { id title slug coverUrl }
    collection: showcase(list: COLLECTION) { id title slug coverUrl }
    """

    func games(for list: ShowcaseList) -> [ProfileGame] {
        switch list {
        case .allTime: return allTime
        case .platinums: return platinums
        case .collection: return collection
        }
    }

    var sortedSocialLinks: [SocialLink] {
        let order = SocialNetwork.allCases.map(\.rawValue)
        return socialLinks.sorted {
            (order.firstIndex(of: $0.network) ?? order.count) < (order.firstIndex(of: $1.network) ?? order.count)
        }
    }
}
