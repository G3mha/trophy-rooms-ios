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
