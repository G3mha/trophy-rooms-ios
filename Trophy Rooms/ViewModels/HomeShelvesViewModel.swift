import Foundation
import Combine

/// A game on the "Popular this week" shelf
struct PopularGame: Identifiable, Decodable {
    let id: String
    let slug: String?
    let title: String?
    let coverUrl: String?
}

/// The two shelves above the Games grid. Both are public, so they load signed out.
/// They're extras: when the load fails they stay empty and hide, and the grid is
/// unaffected.
@MainActor
final class HomeShelvesViewModel: ObservableObject {
    @Published private(set) var popular: [PopularGame] = []
    @Published private(set) var platinums: [ActivityEntry] = []
    /// Until the first load ends; a reload keeps the shelves on screen
    @Published private(set) var isLoading = true

    private struct Response: Decodable {
        let popularGames: [PopularGame]?
        let recentTrophyActivity: [ActivityEntry]?
    }

    func load() async {
        defer { isLoading = false }
        let query = """
        query GetHomeShelves($popularLimit: Int, $activityLimit: Int) {
            popularGames(limit: $popularLimit) {
                id
                slug
                title
                coverUrl
            }
            recentTrophyActivity(limit: $activityLimit) {
                id
                type
                userId
                userName
                gameSlug
                gameTitle
                coverUrl
                releaseId
                runStatus
                happenedAt
            }
        }
        """
        do {
            let response: Response = try await NetworkService.shared.fetch(
                query: query,
                variables: ["popularLimit": 6, "activityLimit": 3]
            )
            popular = (response.popularGames ?? []).filter { $0.slug != nil && $0.title != nil }
            platinums = response.recentTrophyActivity ?? []
        } catch {
            print("Error loading home shelves: \(error)")
        }
    }
}
