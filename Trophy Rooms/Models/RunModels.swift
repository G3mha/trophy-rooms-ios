import Foundation

// The player's side of the catalog API: runs, copies and trophies. The same
// rules as CatalogModels.swift: non-null in the schema decodes non-optional.
// A run's copy, device, method, subscription, notes and updatedAt are the
// owner's only, so they're nil on someone else's run.

/// One time a user plays a release
struct Run: Codable, Identifiable {
    let id: String
    let status: RunStatus?
    let startedAt: String?
    let finishedAt: String?
    let completedAt: String?
    let createdAt: String?
    let updatedAt: String?
    let method: PlayMethod?
    let subscription: RunSubscription?
    let notes: String?
    let device: Platform?
    let copy: Copy?
    let progress: RunProgress?
    let release: Release?
    let achievements: [RunAchievement]?

    /// The run as the screens show it, with its ticks: embed in a Run selection
    static let fields = """
    id
    status
    startedAt
    finishedAt
    completedAt
    createdAt
    updatedAt
    method
    subscription
    notes
    device { id name slug }
    copy { id }
    progress { ticked total }
    release {
        id
        coverUrl
        platform { id name slug }
        edition { id name game { id slug title coverUrl } }
    }
    achievements { id earnedAt achievement { id } }
    """
}

/// A tick on a run, with the server's time for it
struct RunAchievement: Codable, Identifiable {
    let id: String
    let earnedAt: String?
    let achievement: CatalogAchievement?
}

struct RunProgress: Codable {
    let ticked: Int?
    let total: Int?
}

enum RunStatus: String, Codable, CaseIterable {
    case BACKLOG
    case PLAYING
    case PAUSED
    case COMPLETED
    case DROPPED

    var label: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .BACKLOG: return "tray"
        case .PLAYING: return "play.circle"
        case .PAUSED: return "pause.circle"
        case .COMPLETED: return "checkmark.circle"
        case .DROPPED: return "xmark.circle"
        }
    }
}

enum PlayMethod: String, Codable, CaseIterable {
    case NATIVE
    case BACKWARD_COMPATIBLE
    case OFFICIAL_EMULATION
    case EMULATOR
    case FPGA
    case STREAMING

    /// How a run is played, as it reads after "on PlayStation 2, "
    var label: String {
        switch self {
        case .NATIVE: return "native"
        case .BACKWARD_COMPATIBLE: return "backward compatible"
        case .OFFICIAL_EMULATION: return "official emulation"
        case .EMULATOR: return "emulator"
        case .FPGA: return "FPGA"
        case .STREAMING: return "streaming"
        }
    }

    /// The label on its own, as a picker lists it
    var title: String { label.prefix(1).uppercased() + label.dropFirst() }
}

enum RunSubscription: String, Codable, CaseIterable {
    case APPLE_ARCADE
    case NINTENDO_SWITCH_ONLINE
    case PLAYSTATION_PLUS
    case XBOX_GAME_PASS
    case OTHER

    var label: String {
        switch self {
        case .APPLE_ARCADE: return "Apple Arcade"
        case .NINTENDO_SWITCH_ONLINE: return "Nintendo Switch Online"
        case .PLAYSTATION_PLUS: return "PlayStation Plus"
        case .XBOX_GAME_PASS: return "Xbox Game Pass"
        case .OTHER: return "Other"
        }
    }
}

/// Time logged on a run, on a day picked by the player and saved at 00:00 UTC
struct PlaySession: Codable, Identifiable {
    let id: String
    let playedOn: String?
    let minutes: Int?
    let notes: String?
    let createdAt: String?
    let run: Run?

    /// The "yyyy-MM-dd" day it was played
    var dayKey: String { String((playedOn ?? "").prefix(10)) }
}

/// A product the user owns
struct Copy: Codable, Identifiable {
    let id: String
    let condition: ItemCondition?
    let hasBox: Bool?
    let hasDisc: Bool?
    let hasExtras: Bool?
    let hasManual: Bool?
    let isSealed: Bool?
    let notes: String?
    let purchasePrice: Double?
    let purchasedAt: String?
    let createdAt: String?
    let updatedAt: String?
    let product: Product?
}

/// The 100% award for a release. A class, because a Release holds its
/// myTrophy and a Trophy holds its release.
final class Trophy: Codable, Identifiable {
    let id: String
    let earnedAt: String?
    let user: CatalogPublicUser
    let release: Release?
    let run: Run?
}

/// A user as the catalog API shows them to anyone
struct CatalogPublicUser: Codable, Identifiable {
    let id: String
    let name: String?
    let avatarUrl: String?
}

/// createRun, updateRun, deleteRun and setRunAchievement answer with this
struct RunMutationResult: Decodable {
    let success: Bool?
    let error: MutationError?
    let run: Run?
    let trophy: Trophy?
}
