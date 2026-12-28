import SwiftUI

// MARK: - Activity Tab

struct ActivityTab: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ActivitySectionContent(viewModel: viewModel)
            }
            .padding()
            .fillsScrollView(when: viewModel.isLoading || viewModel.errorMessage != nil || viewModel.activities.isEmpty)
        }
        .contentMargins(.bottom, 100, for: .scrollContent)
    }
}

// MARK: - Activity Section Content

private struct ActivitySectionContent: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Activity filter tabs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(ActivityFilter.allCases) { filter in
                        Button {
                            viewModel.selectedFilter = filter
                            viewModel.applyFilter()
                        } label: {
                            FilterChip(title: filter.title, isActive: viewModel.selectedFilter == filter)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Activity content
            if viewModel.isLoading {
                CabinetLoadingView("Loading activity...", layout: .activity)
            } else if let error = viewModel.errorMessage {
                ErrorStateView(error) {
                    Task { await viewModel.fetchActivity() }
                }
                .padding(.vertical, 40)
            } else if viewModel.activities.isEmpty {
                EmptyStateView(
                    icon: .inbox,
                    title: "No activity yet",
                    subtitle: viewModel.selectedFilter == .runs ? "Be the first to start playing a game." : "Be the first to earn a trophy."
                )
            } else {
                ActivityPreview(activities: Array(viewModel.activities.prefix(10)))
            }
        }
    }
}

private struct ActivityPreview: View {
    let activities: [ActivityEntry]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(activities.enumerated()), id: \.element.id) { index, activity in
                if index > 0 {
                    Hairline()
                }
                // The game it's about; the player's profile is a tap away on the leaderboard
                NavigationLink(value: activity.gameSlug.map { Route.game(slug: $0, releaseId: activity.releaseId) } ?? Route.user(id: activity.userId)) {
                    ActivityFeedRow(activity: activity)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
