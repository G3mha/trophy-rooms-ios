import PostHog
import SwiftUI

private enum HomeTab: Int, Hashable {
    case games = 0
    case leaderboard = 1
    case activity = 2
}

struct HomeView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var browseViewModel = GameBrowseViewModel()
    @StateObject private var shelvesViewModel = HomeShelvesViewModel()
    @StateObject private var leaderboardViewModel = LeaderboardViewModel()
    @StateObject private var activityViewModel = ActivityViewModel()
    @State private var showAuth = false
    @State private var searchText = ""
    @State private var selectedPlatformSlug = ""
    @State private var achievementFilter: AchievementFilter = .all
    // Alphabetical puts ASCII-symbol titles on top
    @State private var sortOption: SortOption = .random
    @State private var minAchievementCount = 0
    @State private var gameTypeFilter: GameTypeFilter = .all
    @State private var showFilters = false
    @State private var selectedTab: HomeTab = .games

    private let homeTabs: [InlineTab<HomeTab>] = [
        InlineTab(title: "Games", icon: "gamecontroller.fill", value: .games),
        InlineTab(title: "Leaderboard", icon: "chart.bar.fill", value: .leaderboard),
        InlineTab(title: "Activity", icon: "clock.fill", value: .activity)
    ]

    var activeFilterCount: Int {
        var count = 0
        if !selectedPlatformSlug.isEmpty { count += 1 }
        if achievementFilter != .all { count += 1 }
        if sortOption != .random { count += 1 }
        if minAchievementCount > 0 { count += 1 }
        if gameTypeFilter != .all { count += 1 }
        return count
    }

    /// With a search and no sort picked, results rank by relevance, so no order is sent
    private var filters: BrowseFilters {
        BrowseFilters(
            search: searchText,
            platformSlug: selectedPlatformSlug,
            // The minimum is applied here, not by the API: without this, a random list would page
            // through the whole catalog to find the few games that have trophies
            hasAchievements: achievementFilter.boolValue ?? (minAchievementCount > 0 ? true : nil),
            orderBy: !searchText.isEmpty && sortOption == .random ? nil : sortOption.graphqlValue,
            type: gameTypeFilter.graphqlValue
        )
    }

    var filteredGames: [BrowseGame] {
        browseViewModel.games.filter { $0.slug != nil && $0.achievementCount >= minAchievementCount }
    }

    private func clearFilters() {
        selectedPlatformSlug = ""
        achievementFilter = .all
        sortOption = .random
        minAchievementCount = 0
        gameTypeFilter = .all
    }

    var body: some View {
        NavigationStack {
            page
                .postHogScreenView("Home")
                .background(Theme.bg.ignoresSafeArea())
                .routeDestinations()
                .accountNotice()
        }
        // The tab's way out, not a push's: the next visit opens on other games, already loaded.
        // A list in any other order would come back the same, so it keeps its place.
        .onDisappear {
            if sortOption == .random { Task { await browseViewModel.reload(filters) } }
        }
    }

    private var page: some View {
        TabPager(selection: $selectedTab, tabs: homeTabs.map(\.value)) { tab in
            switch tab {
            case .games:
                GamesGridTab(
                    viewModel: browseViewModel,
                    shelves: shelvesViewModel,
                    games: filteredGames,
                    filters: filters,
                    activeFilterCount: activeFilterCount,
                    onOpenFilters: { showFilters = true },
                    onClearFilters: clearFilters
                )
            case .leaderboard:
                LeaderboardTab(viewModel: leaderboardViewModel)
            case .activity:
                ActivityTab(viewModel: activityViewModel)
            }
        }
        .navigationBar(title: "Home", showAuth: $showAuth)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                InlineTabPicker(selectedTab: $selectedTab, tabs: homeTabs)
            }
        }
        .sheet(isPresented: $showAuth) {
            AuthView()
        }
        .sheet(isPresented: $showFilters) {
            GameFiltersSheet(
                platforms: browseViewModel.platforms,
                selectedPlatformSlug: $selectedPlatformSlug,
                achievementFilter: $achievementFilter,
                sortOption: $sortOption,
                minAchievementCount: $minAchievementCount,
                gameTypeFilter: $gameTypeFilter,
                onReset: clearFilters
            )
        }
        .onChange(of: filters) {
            Task { await browseViewModel.reload(filters) }
        }
        .task {
            async let shelves: Void = shelvesViewModel.load()
            await browseViewModel.fetchPlatforms()
            // This runs again on every return to Home: a loaded grid keeps its pages and scroll place
            if browseViewModel.games.isEmpty { await browseViewModel.reload(filters) }
            await leaderboardViewModel.fetchLeaderboard()
            await activityViewModel.fetchActivity()
            await shelves
        }
    }
}

// MARK: - Games Grid Tab

private struct GamesGridTab: View {
    @ObservedObject var viewModel: GameBrowseViewModel
    @ObservedObject var shelves: HomeShelvesViewModel
    let games: [BrowseGame]
    let filters: BrowseFilters
    let activeFilterCount: Int
    let onOpenFilters: () -> Void
    let onClearFilters: () -> Void

    /// The shelves are for browsing; a search or a filter is a different job
    private var showsShelves: Bool {
        filters.search.isEmpty && activeFilterCount == 0
    }

    var body: some View {
        CatalogGrid(viewModel: viewModel, games: games, filters: filters, skeleton: .home(shelves: showsShelves)) {
            if showsShelves {
                HomeShelves(shelves: shelves)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }

            // Total, not the loaded count - with infinite scroll a
            // running tally of what happens to be on screen is noise
            if viewModel.totalCount > 0 {
                HStack {
                    Text("\(viewModel.totalCount.formatted()) games")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                    Spacer()
                    // Sits with the content it filters, now that the
                    // section pill owns the toolbar's leading slot
                    Button("Filter", systemImage: "line.3.horizontal.decrease", action: onOpenFilters)
                        .buttonStyle(IconButtonStyle(prominent: activeFilterCount > 0))
                        .accessibilityValue(activeFilterCount > 0 ? "\(activeFilterCount) on" : "")
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
        } empty: {
            EmptyStateView(
                icon: .gamepad,
                title: showsShelves ? "No games yet" : "No games match your filters",
                subtitle: showsShelves ? "Be the first to add a game to the library." : nil,
                actionTitle: activeFilterCount > 0 ? "Clear filters" : nil,
                action: activeFilterCount > 0 ? onClearFilters : nil
            )
        }
    }
}

// MARK: - Home Shelves

/// "Popular this week" and "Recent platinums", both public. Each hides when empty.
private struct HomeShelves: View {
    @ObservedObject var shelves: HomeShelvesViewModel

    private var popularEntries: [CoverShelf.Entry] {
        shelves.popular.compactMap { game in
            guard let slug = game.slug, let title = game.title else { return nil }
            return CoverShelf.Entry(id: slug, title: title, coverUrl: game.coverUrl)
        }
    }

    var body: some View {
        if shelves.isLoading {
            // The grid can land first, and the shelves would push it down
            CabinetLoadingView("Loading popular games", layout: .shelves)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 28) {
            CoverShelf(title: "Popular this week", entries: popularEntries) { entry in
                RouteView(.game(slug: entry.id))
            }

            if !shelves.platinums.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Recent Platinums")
                        .font(Theme.display(22, relativeTo: .title2))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(shelves.platinums) { activity in
                            if let slug = activity.gameSlug {
                                NavigationLink(value: Route.game(slug: slug, releaseId: activity.releaseId)) {
                                    PlatinumRow(activity: activity)
                                }
                                .buttonStyle(.plain)
                            } else {
                                PlatinumRow(activity: activity)
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

/// A game someone earned the Platinum in. The section's heading says so, and the covers set the
/// rows apart, so there's no trophy and no line between them.
private struct PlatinumRow: View {
    let activity: ActivityEntry

    var body: some View {
        HStack(spacing: 12) {
            GameCoverCell(coverUrl: activity.coverUrl, title: activity.gameTitle)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.gameTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                Text(activity.displayName)
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Text(activity.earnedAt.relativeDate ?? "")
                .font(.caption)
                .foregroundStyle(Theme.text3)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Game Filters Sheet

private struct GameFiltersSheet: View {
    @Environment(\.dismiss) private var dismiss

    let platforms: [BrowsePlatform]
    @Binding var selectedPlatformSlug: String
    @Binding var achievementFilter: AchievementFilter
    @Binding var sortOption: SortOption
    @Binding var minAchievementCount: Int
    @Binding var gameTypeFilter: GameTypeFilter
    let onReset: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        Picker("Platform", selection: $selectedPlatformSlug) {
                            Text("All platforms").tag("")
                            ForEach(platforms) { platform in
                                Text(platform.name ?? "").tag(platform.slug ?? "")
                            }
                        }

                        Picker("Type", selection: $gameTypeFilter) {
                            ForEach(GameTypeFilter.allCases) { filter in
                                Text(filter.title).tag(filter)
                            }
                        }

                        Picker("Trophies", selection: $achievementFilter) {
                            ForEach(AchievementFilter.allCases) { filter in
                                Text(filter.title).tag(filter)
                            }
                        }

                        Picker("Min trophies", selection: $minAchievementCount) {
                            ForEach(MinAchievementOption.allCases) { option in
                                Text(option.title).tag(option.value)
                            }
                        }
                    } header: {
                        SectionLabel("Filter")
                    }

                    Section {
                        Picker("Sort by", selection: $sortOption) {
                            ForEach(SortOption.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    } header: {
                        SectionLabel("Display")
                    }

                    Section {
                        Button("Reset filters", role: .destructive, action: onReset)
                            .foregroundStyle(Theme.destructive)
                    }
                }
                .themedGroupedRows()
            }
            .themedGroupedList()
            .screenTitle("Filters")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

