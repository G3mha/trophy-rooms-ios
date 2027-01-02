import Foundation
import Combine

/// One cell of the browse grid: a Game, not a platform row
struct BrowseGame: Identifiable, Decodable, Equatable {
    let id: String
    let slug: String?
    let title: String?
    let coverUrl: String?
    let achievementCount: Int
}

struct BrowsePlatform: Identifiable, Decodable, Equatable {
    let id: String
    let slug: String?
    let name: String?
    let hasReleases: Bool?
}

/// What the grid asks the API for. `orderBy` is nil to let a search rank by relevance.
struct BrowseFilters: Equatable {
    var search = ""
    var platformSlug = ""
    var hasAchievements: Bool?
    var orderBy: String?
    var type: String?

    static let random = BrowseFilters(orderBy: SortOption.random.graphqlValue)
}

@MainActor
final class GameBrowseViewModel: ObservableObject {
    @Published private(set) var games: [BrowseGame] = []
    @Published private(set) var platforms: [BrowsePlatform] = []
    // Starts true so the first frame shows the skeleton, not "No games yet"
    @Published private(set) var isLoading = true
    /// Appending the next page, kept apart from `isLoading` so the grid stays on screen
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasNextPage = false
    @Published private(set) var totalCount = 0
    /// Bumped whenever a page lands; infinite scroll re-checks on it
    @Published private(set) var listVersion = 0
    @Published var errorMessage: String?

    private var endCursor: String?
    /// Picks the random order: another on every fresh load, the same for all of that list's pages
    private var seed = 0
    /// Bumped by every fresh load, so a response from an older list is dropped
    private var generation = 0
    private let pageSize = 24

    private struct Page: Decodable {
        struct Edge: Decodable { let node: BrowseGame? }
        struct Info: Decodable { let hasNextPage: Bool; let endCursor: String? }
        let edges: [Edge?]?
        let pageInfo: Info
        let totalCount: Int
    }
    private struct Response: Decodable { let games: Page? }
    private struct PlatformsResponse: Decodable { let platforms: [BrowsePlatform]? }

    func fetchPlatforms() async {
        let query = """
        query GetBrowsePlatforms {
            platforms {
                id
                slug
                name
                hasReleases
            }
        }
        """
        // The filter just stays empty when this fails; the grid doesn't depend on it
        guard let response: PlatformsResponse = try? await NetworkService.shared.fetch(query: query) else { return }
        platforms = (response.platforms ?? []).filter { $0.hasReleases == true && $0.slug != nil && $0.name != nil }
    }

    func reload(_ filters: BrowseFilters) async {
        generation += 1
        let requestGeneration = generation
        seed = Int.random(in: 0...Int(Int32.max))
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        do {
            let page = try await fetchPage(filters, after: nil)
            guard requestGeneration == generation else { return }
            games = Self.nodes(page)
            apply(page)
        } catch {
            guard requestGeneration == generation else { return }
            // A cancelled request (its view went away) isn't a failure
            if !Self.isCancelled(error) { errorMessage = error.localizedDescription }
        }
        isLoading = false
    }

    /// Appends the next page. Does nothing while a load is in flight or at the end.
    func loadMore(_ filters: BrowseFilters) async {
        guard hasNextPage, !isLoading, !isLoadingMore, let cursor = endCursor else { return }
        let requestGeneration = generation
        isLoadingMore = true
        defer { if requestGeneration == generation { isLoadingMore = false } }
        do {
            let page = try await fetchPage(filters, after: cursor)
            guard requestGeneration == generation else { return }
            // Ordering ties across a page boundary can return the same game twice
            let existing = Set(games.map(\.id))
            games += Self.nodes(page).filter { !existing.contains($0.id) }
            apply(page)
        } catch {
            // A failed append keeps the grid; the next scroll near the end tries again
            print("Error loading more games: \(error)")
        }
    }

    private func apply(_ page: Page) {
        endCursor = page.pageInfo.endCursor
        hasNextPage = page.pageInfo.hasNextPage && page.pageInfo.endCursor != nil
        totalCount = page.totalCount
        listVersion += 1
    }

    private static func nodes(_ page: Page) -> [BrowseGame] {
        (page.edges ?? []).compactMap { $0?.node }
    }

    private static func isCancelled(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    private func fetchPage(_ filters: BrowseFilters, after: String?) async throws -> Page {
        let query = """
        query GetGames($first: Int, $after: String, $search: String, $platformSlug: String, $orderBy: GameOrderBy, $seed: Int, $hasAchievements: Boolean, $type: GameType) {
            games(first: $first, after: $after, search: $search, platformSlug: $platformSlug, orderBy: $orderBy, seed: $seed, hasAchievements: $hasAchievements, type: $type) {
                edges {
                    node {
                        id
                        slug
                        title
                        coverUrl
                        achievementCount
                    }
                }
                pageInfo {
                    hasNextPage
                    endCursor
                }
                totalCount
            }
        }
        """
        var variables: [String: Any] = ["first": pageSize, "seed": seed]
        if let after { variables["after"] = after }
        if !filters.search.isEmpty { variables["search"] = filters.search }
        if !filters.platformSlug.isEmpty { variables["platformSlug"] = filters.platformSlug }
        if let hasAchievements = filters.hasAchievements { variables["hasAchievements"] = hasAchievements }
        if let orderBy = filters.orderBy { variables["orderBy"] = orderBy }
        if let type = filters.type { variables["type"] = type }
        let response: Response = try await NetworkService.shared.fetch(query: query, variables: variables)
        guard let page = response.games else {
            throw NSError(domain: "GameBrowse", code: 0, userInfo: [NSLocalizedDescriptionKey: "The catalog returned no games."])
        }
        return page
    }
}
