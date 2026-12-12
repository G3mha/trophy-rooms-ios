import Foundation

/// Reports and blocks. Every mutation answers ModerationResult, so AdminAPI.write
/// throws the server's message when one is refused.
enum ModerationAPI {
    static let report = """
    mutation ReportContent($input: ReportContentInput!) { reportContent(input: $input) { success error { message } } }
    """

    static let block = """
    mutation BlockUser($userId: ID!) { blockUser(userId: $userId) { success error { message } } }
    """

    static let unblock = """
    mutation UnblockUser($userId: ID!) { unblockUser(userId: $userId) { success error { message } } }
    """

    static let blockedPeople = """
    query MyBlockedUsers { myBlockedUsers { id name avatarUrl } }
    """

    static func sendReport(target: ReportTarget, targetId: String, draft: ReportDraft) async throws {
        var input: [String: Any] = ["target": target.rawValue, "targetId": targetId, "reason": draft.reason.rawValue]
        if let details = draft.trimmedDetails { input["details"] = details }
        try await AdminAPI.write(report, ["input": input])
    }

    static func setBlocked(_ blocked: Bool, userId: String) async throws {
        try await AdminAPI.write(blocked ? block : unblock, ["userId": userId])
    }
}
