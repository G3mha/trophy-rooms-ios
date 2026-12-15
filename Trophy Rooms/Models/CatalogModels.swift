import Foundation

// The catalog API's Game, Edition, Release, Product, DLC and achievement lists.
// A field the schema marks non-null decodes non-optional, so a document that
// leaves it out fails loudly instead of decoding as nil; ids are non-optional
// too. Every other field is optional because documents select different parts.
// Dates stay the server's ISO 8601 strings.

struct CatalogGame: Codable, Identifiable {
    let id: String
    let slug: String?
    let title: String?
    let description: String?
    let coverUrl: String?
    let developer: String?
    let publisher: String?
    let genre: String?
    let firstReleaseDate: String?
    let type: GameType?
    let achievementCount: Int
    let trophyCount: Int
    let editions: [Edition]?
    let releases: [Release]?
    let achievementSets: [CatalogAchievementSet]?
    let dlcs: [CatalogDLC]?
    let relations: [GameRelation]?
}

/// A game as another type links to it
struct GameRef: Codable, Identifiable {
    let id: String
    let slug: String?
    let title: String?
    let coverUrl: String?
    let type: GameType?
    /// What a product holding one of the game's releases can include
    let dlcs: [CatalogDLC]?
}

struct GameRelation: Codable, Identifiable {
    let id: String
    let kind: GameRelationKind?
    let fromGame: GameRef?
    let toGame: GameRef?
}

enum GameRelationKind: String, Codable, CaseIterable {
    case BASED_ON
    case REMAKE_OF
}

struct Edition: Codable, Identifiable {
    let id: String
    let name: String?
    let slug: String?
    let description: String?
    let isDefault: Bool?
    let game: GameRef?
    let includedDlcs: [CatalogDLC]?
    let releases: [Release]?
}

/// An edition on a platform: what a run plays and a trophy is for
struct Release: Codable, Identifiable {
    let id: String
    let coverUrl: String?
    let description: String?
    let platform: Platform?
    let edition: Edition?
    let releaseDates: [ReleaseDate]?
    let achievementSets: [CatalogAchievementSet]?
    let gatingAchievementSets: [CatalogAchievementSet]?
    /// Select it on one release at a time: it costs a query per release
    let myTrophy: Trophy?
}

struct ReleaseDate: Codable, Hashable {
    let date: String?
    let region: Region?
}

/// Something that was sold: a box, a cartridge, a download. A Copy is one the user owns.
struct Product: Codable, Identifiable {
    let id: String
    let name: String?
    let format: ProductFormat?
    let region: Region?
    let variant: String?
    let barcode: String?
    let serial: String?
    let storefront: String?
    let contents: [String]?
    let mediaCount: Int?
    let releaseDate: String?
    let frontImageUrl: String?
    let backImageUrl: String?
    let platform: Platform?
    let releases: [Release]?
    let includedDlcs: [CatalogDLC]?
    let createdBy: CatalogPublicUser?
}

enum ProductFormat: String, Codable, CaseIterable {
    case CARD
    case CARTRIDGE
    case DIGITAL
    case DISC
    case DOWNLOAD_CODE

    var label: String {
        switch self {
        case .CARD: return "Game card"
        case .CARTRIDGE: return "Cartridge"
        case .DIGITAL: return "Digital"
        case .DISC: return "Disc"
        case .DOWNLOAD_CODE: return "Download code"
        }
    }
}

enum Region: String, Codable, CaseIterable {
    case NORTH_AMERICA
    case EUROPE
    case JAPAN
    case ASIA
    case AUSTRALIA
    case BRAZIL
    case KOREA
    case WORLDWIDE
    case OTHER

    var label: String {
        switch self {
        case .NORTH_AMERICA: return "North America"
        case .OTHER: return "Other region"
        default: return rawValue.capitalized
        }
    }

    /// The region as collectors write it, for cards and rows, as the web's REGION_CODES
    var code: String {
        switch self {
        case .NORTH_AMERICA: return "NTSC-U"
        case .EUROPE: return "PAL"
        case .JAPAN: return "NTSC-J"
        case .ASIA: return "NTSC-C"
        case .KOREA: return "NTSC-K"
        case .AUSTRALIA: return "PAL-AU"
        case .BRAZIL: return "BR"
        case .WORLDWIDE: return "Region free"
        case .OTHER: return "Other region"
        }
    }

    /// Pickers and details name the region and teach its code: "North America (NTSC-U)"
    var optionLabel: String {
        switch self {
        case .WORLDWIDE: return "Worldwide (region free)"
        case .OTHER: return label
        default: return "\(label) (\(code))"
        }
    }
}

extension Product {
    /// "PAL · Nintendo Selects", as the web shows a product. The medium shows as its icon on a
    /// loose copy, so it isn't spelled out.
    var line: String {
        [region?.code, variant].compactMap { $0 }.joined(separator: " · ")
    }
}

/// DLC.releases, achievementSets and soldForReleases are non-null lists, so they
/// stay out of this shared shape: the screen that selects them decodes them beside it.
struct CatalogDLC: Codable, Identifiable {
    let id: String
    let name: String?
    let slug: String?
    let type: DLCType?
    let description: String?
    let coverUrl: String?
    let game: GameRef?
}

struct CatalogAchievementSet: Codable, Identifiable {
    let id: String
    let title: String?
    let type: AchievementSetType?
    let visibility: AchievementSetVisibility?
    /// Whether the viewer made the list; nil when signed out
    let createdByMe: Bool?
    let countsTowardTrophy: Bool?
    let achievementCount: Int
    let game: GameRef
    let dlc: CatalogDLC?
    let releases: [Release]?
    let achievements: [CatalogAchievement]?
}

/// Whether the viewer earned it lives on a run, as a RunAchievement
struct CatalogAchievement: Codable, Identifiable {
    let id: String
    let title: String?
    let description: String?
    let iconUrl: String?
    let tier: AchievementTier?
    /// 0 to 100; nil when nobody has played a release the list links to
    let earnedPercent: Double?
}
