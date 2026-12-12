import Foundation

/// The viewer's trophies, every page of them. The Trophy Room lists them and
/// the profile editor derives its Top Platinums candidates from them.
enum TrophyFeed {
    /// A trophy with its release and game, and the run that holds it
    static let fields = """
    id
    earnedAt
    user { id }
    run { id }
    release {
        id
        platform { id name slug }
        edition { id name game { id slug title coverUrl } }
    }
    """

    private static let query = """
    query MyTrophies($after: String) {
        myTrophies(first: 100, after: $after) {
            pageInfo { hasNextPage endCursor }
            edges { node { \(TrophyFeed.fields) } }
        }
    }
    """

    private struct Response: Decodable {
        struct Page: Decodable {
            struct Edge: Decodable { let node: Trophy? }
            struct Info: Decodable {
                let hasNextPage: Bool
                let endCursor: String?
            }
            let pageInfo: Info
            let edges: [Edge?]?
        }
        let myTrophies: Page?
    }

    /// Newest first, as the API gives them. Stops at `maxPages` pages of 100.
    static func mine(maxPages: Int = 10) async throws -> [Trophy] {
        var trophies: [Trophy] = []
        var cursor: String?
        for _ in 0..<maxPages {
            let response: Response = try await NetworkService.shared.fetch(
                query: query,
                variables: ["after": cursor as Any? ?? NSNull()]
            )
            guard let page = response.myTrophies else { break }
            trophies += (page.edges ?? []).compactMap { $0?.node }
            guard page.pageInfo.hasNextPage, let next = page.pageInfo.endCursor else { break }
            cursor = next
        }
        return trophies
    }
}
