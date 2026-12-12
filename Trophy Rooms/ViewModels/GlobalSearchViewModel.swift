import Foundation
import Combine

class GlobalSearchViewModel: ObservableObject {
    @Published var results: GlobalSearchResults?
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var searchTask: Task<Void, Never>?
    /// The newest query; a slower, older response must not replace its results
    private var latestQuery = ""

    var items: [GlobalSearchItem] {
        results?.items ?? []
    }

    var hasResults: Bool {
        !(results?.items.isEmpty ?? true)
    }

    func search(query: String) async {
        // Cancel previous search
        searchTask?.cancel()

        let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
        latestQuery = trimmedQuery

        // Clear results if query is too short
        if trimmedQuery.count < 2 {
            DispatchQueue.main.async {
                self.results = nil
                self.isLoading = false
            }
            return
        }

        DispatchQueue.main.async {
            self.isLoading = true
            self.errorMessage = nil
        }

        let graphqlQuery = """
        query GlobalSearch($query: String!, $limit: Int) {
            globalSearch(query: $query, limit: $limit) {
                items {
                    id
                    type
                    title
                    coverUrl
                    subtitle
                    gameSlug
                    platformSlugs
                    releaseYear
                }
                totalCount
            }
        }
        """

        do {
            let response: GlobalSearchResponse = try await NetworkService.shared.fetch(
                query: graphqlQuery,
                variables: ["query": trimmedQuery, "limit": 30]
            )
            DispatchQueue.main.async {
                guard trimmedQuery == self.latestQuery else { return }
                self.results = response.globalSearch ?? .empty
                self.isLoading = false
                self.errorMessage = nil
            }
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
            DispatchQueue.main.async {
                guard trimmedQuery == self.latestQuery else { return }
                self.results = .empty
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
    }

    func clearResults() {
        searchTask?.cancel()
        latestQuery = ""
        results = nil
        isLoading = false
        errorMessage = nil
    }
}
