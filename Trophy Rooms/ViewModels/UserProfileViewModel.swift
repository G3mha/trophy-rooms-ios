import Foundation
import Combine

class UserProfileViewModel: ObservableObject {
    @Published var user: PublicUserWithAchievements?
    /// The player's runs under way, newest first. Only the fields a run shows to anyone.
    @Published var runs: [Run] = []
    // Starts true so the first frame shows the skeleton, not "User not found"
    @Published var isLoading = true
    @Published var errorMessage: String?

    /// Playing or paused: the runs a profile shows as in progress, newest first
    static func inProgress(_ runs: [Run]) -> [Run] {
        runs.filter { $0.status == .PLAYING || $0.status == .PAUSED }
            .sorted { ($0.createdAt ?? "") > ($1.createdAt ?? "") }
    }

    // A run's copy, device, method, subscription and notes are its owner's
    // only, so they stay out of this selection
    private static let runFields = """
        id
        status
        startedAt
        createdAt
        progress { ticked total }
        release {
            id
            coverUrl
            platform { id name slug }
            edition { id name game { id slug title coverUrl } }
        }
    """

    /// The server's completionRate runs 0 to 100, with one decimal
    static func completionText(_ rate: Float) -> String {
        "\(Int(rate.rounded()))%"
    }

    /// Blocks or unblocks, then reads the profile again. The message of a refusal, or nil.
    func setBlocked(_ blocked: Bool, userId: String) async -> String? {
        do {
            try await ModerationAPI.setBlocked(blocked, userId: userId)
        } catch {
            return error.localizedDescription
        }
        await fetchUserProfile(userId: userId)
        return nil
    }

    func fetchUserProfile(userId: String) async {
        DispatchQueue.main.async {
            self.isLoading = true
            self.errorMessage = nil
        }

        // By status on the server: the newest 100 runs of any status can all be backlog
        let query = """
        query GetUserProfile($userId: ID!) {
            user(id: $userId) {
                id
                name
                createdAt
                achievementCount
                trophyCount
                gamesPlayedCount
                isBlockedByMe
                \(ProfileDetails.fields)
                stats {
                    goldCount
                    silverCount
                    bronzeCount
                    completionRate
                }
            }
            playing: userRuns(userId: $userId, status: PLAYING, first: 100) { \(Self.runFields) }
            paused: userRuns(userId: $userId, status: PAUSED, first: 100) { \(Self.runFields) }
        }
        """

        do {
            let response: UserProfileQueryResponse = try await NetworkService.shared.fetch(
                query: query,
                variables: ["userId": userId]
            )
            DispatchQueue.main.async {
                self.user = response.user
                self.runs = Self.inProgress(response.playing + response.paused)
                self.isLoading = false
            }
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
    }
}

// MARK: - Response Types

struct UserProfileQueryResponse: Decodable {
    let user: PublicUserWithAchievements?
    let playing: [Run]
    let paused: [Run]
}

struct PublicUserWithAchievements: Decodable, Identifiable {
    let id: String
    let name: String?
    let createdAt: String?
    let achievementCount: Int
    let trophyCount: Int
    let gamesPlayedCount: Int
    /// A person the viewer blocked still answers, so the profile can offer Unblock
    let isBlockedByMe: Bool?
    let stats: UserProfileStats?
    let bio: String?
    let avatarUrl: String?
    let socialLinks: [SocialLink]
    let allTime: [ProfileGame]
    let platinums: [ProfileGame]
    let collection: [ProfileGame]

    var profile: ProfileDetails {
        ProfileDetails(
            bio: bio,
            avatarUrl: avatarUrl,
            socialLinks: socialLinks,
            allTime: allTime,
            platinums: platinums,
            collection: collection
        )
    }
}
