import Foundation
import Combine

class UserProfileViewModel: ObservableObject {
    @Published var user: PublicUserWithAchievements?
    @Published var recentAchievements: [UserAchievementItem] = []
    // Starts true so the first frame shows the skeleton, not "User not found"
    @Published var isLoading = true
    @Published var errorMessage: String?

    func fetchUserProfile(userId: String) async {
        DispatchQueue.main.async {
            self.isLoading = true
            self.errorMessage = nil
        }

        let query = """
        query GetUserProfile($userId: ID!) {
            user(id: $userId) {
                id
                name
                createdAt
                achievementCount
                trophyCount
                gamesWithAchievementsCount
                \(ProfileDetails.fields)
                stats {
                    goldCount
                    silverCount
                    bronzeCount
                    completionRate
                }
                recentAchievements {
                    id
                    createdAt
                    achievement {
                        id
                        title
                        description
                        iconUrl
                        tier
                        achievementSet {
                            id
                            gameFamily {
                                id
                                title
                                coverUrl
                            }
                        }
                    }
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
                self.recentAchievements = response.user?.recentAchievements ?? []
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
}

struct PublicUserWithAchievements: Decodable, Identifiable {
    let id: String
    let name: String?
    let createdAt: String?
    let achievementCount: Int
    let trophyCount: Int
    let gamesWithAchievementsCount: Int
    let stats: UserProfileStats?
    let recentAchievements: [UserAchievementItem]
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

struct UserAchievementItem: Decodable, Identifiable {
    let id: String
    let createdAt: String
    let achievement: AchievementWithGame

    struct AchievementWithGame: Decodable {
        let id: String
        let title: String
        let description: String?
        let iconUrl: String?
        let tier: AchievementTier?
        let achievementSet: AchievementSetWithGame

        struct AchievementSetWithGame: Decodable {
            let id: String
            let gameFamily: GameBasic

            struct GameBasic: Decodable {
                let id: String
                let title: String
                let coverUrl: String?
            }
        }
    }
}
