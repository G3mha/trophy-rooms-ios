import Foundation
import Combine

enum ActivityFilter: String, CaseIterable, Identifiable {
    case all
    case runs
    case trophies

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .runs: return "Runs"
        case .trophies: return "Platinums"
        }
    }
}

class ActivityViewModel: ObservableObject {
    @Published var activities: [ActivityEntry] = []
    @Published var selectedFilter: ActivityFilter = .all
    // Starts true: Home loads this tab after the games, and it isn't empty until then
    @Published var isLoading = true
    @Published var errorMessage: String?

    private var allActivities: [ActivityEntry] = []

    var filteredActivities: [ActivityEntry] {
        switch selectedFilter {
        case .all:
            return allActivities
        case .runs:
            return allActivities.filter { $0.type.lowercased() == "run" }
        case .trophies:
            return allActivities.filter { $0.type.lowercased() == "trophy" }
        }
    }

    func fetchActivity() async {
        DispatchQueue.main.async {
            self.isLoading = true
            self.errorMessage = nil
        }

        let query = """
        query GetActivityFeed($limit: Int) {
            activityFeed(limit: $limit) {
                id
                type
                userId
                userName
                gameSlug
                gameTitle
                releaseId
                runStatus
                happenedAt
            }
        }
        """

        let variables: [String: Any] = ["limit": 50]

        do {
            let response: ActivityResponse = try await NetworkService.shared.fetch(query: query, variables: variables)
            DispatchQueue.main.async {
                self.allActivities = response.activityFeed
                self.activities = self.filteredActivities
                self.isLoading = false
            }
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
    }

    func applyFilter() {
        activities = filteredActivities
    }
}
