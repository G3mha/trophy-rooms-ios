import Foundation
import Combine

class UserProfileViewModel: ObservableObject {
    @Published var user: PublicUserWithAchievements?
    /// The player's runs under way, newest first. Only the fields a run shows to anyone.
    @Published var runs: [Run] = []
    // Starts true so the first frame shows the skeleton, not "User not found"
    @Published var isLoading = true
    @Published var errorMessage: String?

    /// Playing or paused: the runs a profile shows as in progress
    static func inProgress(_ runs: [Run]) -> [Run] {
        runs.filter { $0.status == .PLAYING || $0.status == .PAUSED }
    }

    /// The server's completionRate runs 0 to 100, with one decimal
    static func completionText(_ rate: Float) -> String {
        "\(Int(rate.rounded()))%"
    }

    func fetchUserProfile(userId: String) async {
        DispatchQueue.main.async {
            self.isLoading = true
            self.errorMessage = nil
        }

        // A run's copy, device, method, subscription and notes are its owner's
        // only, so they stay out of this selection
        let query = """
        query GetUserProfile($userId: ID!) {
            user(id: $userId) {
                id
                name
                createdAt
                achievementCount
                trophyCount
                gamesPlayedCount
                \(ProfileDetails.fields)
                stats {
                    goldCount
                    silverCount
                    bronzeCount
                    completionRate
                }
            }
            userRuns(userId: $userId, first: 100) {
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
            }
        }
        """

        do {
            let response: UserProfileQueryResponse = try await NetworkService.shared.fetch(
                query: query,
                variables: ["userId": userId]
            )
            DispatchQueue.main.async {
                self.user = response.user
                self.runs = Self.inProgress(response.userRuns)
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
    let userRuns: [Run]
}

struct PublicUserWithAchievements: Decodable, Identifiable {
    let id: String
    let name: String?
    let createdAt: String?
    let achievementCount: Int
    let trophyCount: Int
    let gamesPlayedCount: Int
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
