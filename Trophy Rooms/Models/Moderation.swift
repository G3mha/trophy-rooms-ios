import Foundation

/// What a report is about. New enums only: shipped builds fail to decode an unknown value.
nonisolated enum ReportTarget: String, Codable {
    case user = "USER"
    case product = "PRODUCT"
    case list = "LIST"
}

nonisolated enum ReportReason: String, Codable, CaseIterable {
    case spam = "SPAM"
    case offensive = "OFFENSIVE"
    case wrongInfo = "WRONG_INFO"
    case other = "OTHER"

    var label: String {
        switch self {
        case .spam: "Spam"
        case .offensive: "Offensive"
        case .wrongInfo: "Wrong info"
        case .other: "Something else"
        }
    }
}

/// What the person has typed into the report sheet
nonisolated struct ReportDraft {
    static let maxDetails = 500

    var reason: ReportReason = .spam
    var details = ""

    /// Trimmed; nil when empty, which the API reads as no details
    var trimmedDetails: String? {
        let text = details.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    var isTooLong: Bool { (trimmedDetails?.count ?? 0) > Self.maxDetails }
}

/// A person the viewer blocked
nonisolated struct BlockedPerson: Decodable, Identifiable {
    let id: String
    let name: String?
    let avatarUrl: String?
}

/// What an admin does about a reported item. The API's own list, so the cases
/// mirror it; `allowed(for:)` is the subset each kind of item takes.
nonisolated enum ModerationAction: String, Codable {
    case dismiss = "DISMISS"
    case clearName = "CLEAR_NAME"
    case clearBio = "CLEAR_BIO"
    case removeAvatar = "REMOVE_AVATAR"
    case removeSocialLinks = "REMOVE_SOCIAL_LINKS"
    case removeProductPhotos = "REMOVE_PRODUCT_PHOTOS"
    case makeListPrivate = "MAKE_LIST_PRIVATE"
    case suspendOwner = "SUSPEND_OWNER"

    var label: String {
        switch self {
        case .dismiss: "Dismiss"
        case .clearName: "Clear name"
        case .clearBio: "Clear bio"
        case .removeAvatar: "Remove avatar"
        case .removeSocialLinks: "Remove social handles"
        case .removeProductPhotos: "Remove photos"
        case .makeListPrivate: "Make private"
        case .suspendOwner: "Suspend"
        }
    }

    /// The API's rules, in the order the buttons show. Edit and Delete are separate calls.
    static func allowed(for target: ReportTarget) -> [ModerationAction] {
        switch target {
        case .user: [.dismiss, .clearName, .clearBio, .removeAvatar, .removeSocialLinks, .suspendOwner]
        case .product: [.dismiss, .removeProductPhotos, .suspendOwner]
        case .list: [.dismiss, .makeListPrivate, .suspendOwner]
        }
    }
}

/// An item with open reports, as the admin queue lists it
nonisolated struct ReportGroup: Decodable, Identifiable {
    let target: ReportTarget
    let targetId: String
    let title: String
    let imageUrl: String?
    /// A list's game, for the link to it
    let gameSlug: String?
    /// The person behind the item; nil when they deleted their account
    let ownerId: String?
    let ownerSuspended: Bool
    let count: Int
    let reasons: [ReportReason]
    let latestAt: String

    var id: String { "\(target.rawValue)-\(targetId)" }
}

/// One report on an item
nonisolated struct ReportEntry: Decodable {
    struct Reporter: Decodable {
        let id: String?
        let name: String?
    }

    let reason: ReportReason
    let details: String?
    let createdAt: String?
    /// Nil when the reporter deleted their account
    let reporter: Reporter?
}
