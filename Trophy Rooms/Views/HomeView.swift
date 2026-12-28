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
    // Curated games first - alphabetical puts ASCII-symbol titles on top
    @State private var sortOption: SortOption = .mostAchievements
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
        if sortOption != .mostAchievements { count += 1 }
        if minAchievementCount > 0 { count += 1 }
        if gameTypeFilter != .all { count += 1 }
        return count
    }

    /// With a search and no sort picked, results rank by relevance, so no order is sent
    private var filters: BrowseFilters {
        BrowseFilters(
            search: searchText,
            platformSlug: selectedPlatformSlug,
            hasAchievements: achievementFilter.boolValue,
            orderBy: !searchText.isEmpty && sortOption == .mostAchievements ? nil : sortOption.graphqlValue,
            type: gameTypeFilter.graphqlValue
        )
    }

    var filteredGames: [BrowseGame] {
        browseViewModel.games.filter { $0.slug != nil && $0.achievementCount >= minAchievementCount }
    }

    // scrollPosition(id:) needs an optional binding; it reports nil mid-swipe,
    // which must not clear the selected tab.
    private var pagedTabSelection: Binding<HomeTab?> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                if let newTab {
                    selectedTab = newTab
                }
            }
        )
    }

    var body: some View {
        Group {
                // MARK: - Tabbed Content
                    // Tab content — a paging ScrollView instead of TabView(.page):
                    // the UIKit-backed pager re-applies the window's bottom safe area
                    // inside each page, keeping content from reaching the screen bottom.
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            // MARK: - Games Tab
                            GamesGridTab(
                                viewModel: browseViewModel,
                                shelves: shelvesViewModel,
                                games: filteredGames,
                                filters: filters,
                                activeFilterCount: activeFilterCount,
                                onOpenFilters: { showFilters = true },
                                onClearFilters: {
                                    selectedPlatformSlug = ""
                                    achievementFilter = .all
                                    sortOption = .mostAchievements
                                    minAchievementCount = 0
                                    gameTypeFilter = .all
                                },
                                onRetry: { Task { await browseViewModel.reload(filters) } }
                            )
                            .containerRelativeFrame(.horizontal)
                            .id(HomeTab.games)

                            // MARK: - Leaderboard Tab
                            LeaderboardTab(viewModel: leaderboardViewModel)
                                .containerRelativeFrame(.horizontal)
                                .id(HomeTab.leaderboard)

                            // MARK: - Activity Tab
                            ActivityTab(viewModel: activityViewModel)
                                .containerRelativeFrame(.horizontal)
                                .id(HomeTab.activity)
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollIndicators(.hidden)
                    .scrollPosition(id: pagedTabSelection)
                // Extend under the floating tab bar so page content can scroll beneath it.
                // The pager's pages sit under the nav bar, so its top edge effect is always on.
                // RootView's soft style keeps that invisible over the empty background and
                // fades the content that scrolls under, as on every other screen.
                .ignoresSafeArea(.container, edges: .bottom)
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
                gameTypeFilter: $gameTypeFilter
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
    let onRetry: () -> Void

    @State private var isNearEnd = false

    /// The shelves are for browsing; a search or a filter is a different job
    private var showsShelves: Bool {
        filters.search.isEmpty && activeFilterCount == 0
    }

    private let columns = GameCoverGridLayout.columns()

    /// How far above the footer scrolling starts the next fetch
    private static let prefetchDistance: CGFloat = 600

    private struct PageTrigger: Equatable {
        let isNearEnd: Bool
        let listVersion: Int
    }

    /// Sits below the grid; scrolling near it loads the next page.
    ///
    /// The plain VStack builds this footer up front, so .onAppear and .task
    /// fire even when it is far below the fold - keyed on the row count
    /// alone, every append triggered the next one until the whole catalog
    /// had loaded. Loading is gated on scroll visibility instead, and
    /// re-checked whenever a page lands in case the new rows didn't fill the
    /// screen.
    private var loadMoreFooter: some View {
        ProgressView()
            .controlSize(.small)
            .tint(Theme.text2)
            .frame(height: 88)
            .frame(maxWidth: .infinity)
            // Visibility is tracked on a taller zone ending at the spinner,
            // not the spinner itself. The scroll view's bottom content margin
            // doesn't count as visible, so a spinner resting there read as
            // off screen and the next page never loaded. The extra height
            // also starts the fetch a little before the end.
            .background(alignment: .bottom) {
                Color.clear
                    .frame(height: Self.prefetchDistance)
                    .onScrollVisibilityChange(threshold: 0.01) { isNearEnd = $0 }
            }
            .onDisappear { isNearEnd = false }
            .onChange(of: PageTrigger(isNearEnd: isNearEnd, listVersion: viewModel.listVersion), initial: true) {
                guard isNearEnd else { return }
                // Unstructured on purpose: .task(id:) is cancelled whenever
                // the trigger changes, so the zone leaving view for a frame
                // as new rows land would abandon the append in flight.
                Task {
                    await viewModel.loadMore(filters)
                }
            }
    }

    var body: some View {
        if viewModel.isLoading && viewModel.games.isEmpty {
            CabinetLoadingView("Loading games...", layout: .home(shelves: showsShelves))
        } else if let error = viewModel.errorMessage, viewModel.games.isEmpty {
            // Only when there is nothing to show: a failed append never
            // replaces a grid the user has already scrolled through
            ErrorStateView(error, retryAction: onRetry)
        } else {
            ScrollView {
                VStack(spacing: 0) {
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
                            Button(action: onOpenFilters) {
                                HStack(spacing: 5) {
                                    Image(systemName: "line.3.horizontal.decrease")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text("Filter")
                                        .font(.subheadline.weight(.medium))
                                    if activeFilterCount > 0 {
                                        Text("\(activeFilterCount)")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Theme.bg)
                                            .frame(minWidth: 16, minHeight: 16)
                                            .background(Circle().fill(Color.accentColor))
                                    }
                                }
                                .foregroundStyle(activeFilterCount > 0 ? Color.accentColor : .secondary)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }

                    if games.isEmpty {
                        EmptyStateView(
                            icon: .gamepad,
                            title: showsShelves ? "No games yet" : "No games match your filters",
                            subtitle: showsShelves ? "Be the first to add a game to the library." : nil,
                            actionTitle: activeFilterCount > 0 ? "Clear filters" : nil,
                            action: activeFilterCount > 0 ? onClearFilters : nil
                        )
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(games) { game in
                                if let slug = game.slug {
                                    NavigationLink(value: Route.game(slug: slug)) {
                                        GameCoverCell(coverUrl: game.coverUrl, title: game.title ?? "")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 12)
                    }

                    // Infinite scroll: the grid keeps growing as you reach the
                    // end. Page numbers are meaningless in a 47k-title catalog -
                    // finding a specific game is search's job.
                    // Lives outside the grid at a fixed height so appending a
                    // page never reflows the row the spinner was sitting in.
                    if viewModel.hasNextPage {
                        loadMoreFooter
                    }

                }
                .fillsScrollView(when: games.isEmpty)
            }
            .contentMargins(.bottom, 100, for: .scrollContent)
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
                        Button("Reset filters", role: .destructive) {
                            selectedPlatformSlug = ""
                            achievementFilter = .all
                            sortOption = .mostAchievements
                            minAchievementCount = 0
                            gameTypeFilter = .all
                        }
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

