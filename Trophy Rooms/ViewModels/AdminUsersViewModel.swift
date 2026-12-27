import Foundation
import Combine

/// Users, newest first or by search, a page at a time; admins only
class AdminUsersViewModel: ObservableObject {
    private struct Answer: Decodable { let users: AdminAPI.Connection<AdminData.User>? }

    @Published var users: [AdminData.User] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var hasMore = false
    @Published var errorMessage: String?
    /// A load more or a role change that failed; the list stays
    @Published var actionError: String?

    private var query = ""
    private var cursor: String?
    private var generation = 0

    func searchUsers(query: String) async {
        let term = query.trimmingCharacters(in: .whitespaces)
        self.query = term
        generation += 1
        let mine = generation
        isLoading = true
        errorMessage = nil
        do {
            let page = try await fetchPage(after: nil)
            guard mine == generation else { return }
            users = page.users
            cursor = page.next
            hasMore = page.next != nil
            isLoading = false
        } catch is CancellationError {
        } catch {
            guard mine == generation else { return }
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    func loadMore() async {
        guard hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        actionError = nil
        let mine = generation
        defer { isLoadingMore = false }
        do {
            let page = try await fetchPage(after: cursor)
            guard mine == generation else { return }
            let known = Set(users.map(\.id))
            users += page.users.filter { !known.contains($0.id) }
            cursor = page.next
            hasMore = page.next != nil
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func fetchPage(after: String?) async throws -> (users: [AdminData.User], next: String?) {
        var variables: [String: Any] = [:]
        if !query.isEmpty { variables["search"] = query }
        if let after { variables["after"] = after }
        let answer: Answer = try await AdminAPI.read(AdminAPI.users, variables)
        let page = answer.users
        return (page?.nodes ?? [], page?.pageInfo.hasNextPage == true ? page?.pageInfo.endCursor : nil)
    }

    func setUserRole(userId: String, role: UserRole) async -> Bool {
        actionError = nil
        do {
            try await AdminAPI.write(AdminAPI.setUserRole, ["userId": userId, "role": role.rawValue])
            if let index = users.firstIndex(where: { $0.id == userId }) {
                let user = users[index]
                users[index] = AdminData.User(id: user.id, name: user.name, email: user.email, role: role, suspendedAt: user.suspendedAt, suspensionReason: user.suspensionReason)
            }
            return true
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }

    /// Suspends with an optional reason, or lifts the suspension; the row follows the answer
    func setSuspended(_ suspended: Bool, userId: String, reason: String = "") async {
        actionError = nil
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if suspended {
                var variables: [String: Any] = ["userId": userId]
                if !trimmed.isEmpty { variables["reason"] = trimmed }
                try await AdminAPI.write(AdminAPI.suspendUser, variables)
            } else {
                try await AdminAPI.write(AdminAPI.unsuspendUser, ["userId": userId])
            }
            if let index = users.firstIndex(where: { $0.id == userId }) {
                users[index].suspendedAt = suspended ? ISO8601DateFormatter().string(from: Date()) : nil
                users[index].suspensionReason = suspended && !trimmed.isEmpty ? trimmed : nil
            }
        } catch {
            actionError = error.localizedDescription
        }
    }
}
