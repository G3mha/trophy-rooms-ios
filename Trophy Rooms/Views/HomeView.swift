import SwiftUI

private enum HomeTab: Int, Hashable {
    case games = 0
    case leaderboard = 1
    case activity = 2
}

struct HomeView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var gameListViewModel = GameListViewModel()
    @StateObject private var leaderboardViewModel = LeaderboardViewModel()
    @StateObject private var activityViewModel = ActivityViewModel()
    @State private var showAuth = false
    @State private var searchText = ""
    @State private var selectedPlatformId = ""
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
        if !selectedPlatformId.isEmpty { count += 1 }
        if achievementFilter != .all { count += 1 }
        if sortOption != .mostAchievements { count += 1 }
        if minAchievementCount > 0 { count += 1 }
        if gameTypeFilter != .all { count += 1 }
        return count
    }

    var filteredGameGroups: [GameGroup] {
        gameListViewModel.gameGroups.filter { group in
            group.totalAchievementCount >= minAchievementCount
        }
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
                                viewModel: gameListViewModel,
                                filteredGameGroups: filteredGameGroups,
                                searchText: searchText,
                                selectedPlatformId: selectedPlatformId,
                                achievementFilter: achievementFilter,
                                sortOption: sortOption,
                                gameTypeFilter: gameTypeFilter,
                                activeFilterCount: activeFilterCount,
                                onOpenFilters: { showFilters = true }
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
                platforms: gameListViewModel.platforms,
                selectedPlatformId: $selectedPlatformId,
                achievementFilter: $achievementFilter,
                sortOption: $sortOption,
                minAchievementCount: $minAchievementCount,
                gameTypeFilter: $gameTypeFilter
            )
        }
        .onChange(of: selectedPlatformId) {
            Task {
                await gameListViewModel.fetchGames(
                    search: searchText,
                    platformId: selectedPlatformId,
                    hasAchievements: achievementFilter.boolValue,
                    orderBy: sortOption.graphqlValue,
                    type: gameTypeFilter.graphqlValue,
                    page: 1
                )
            }
        }
        .onChange(of: achievementFilter) {
            Task {
                await gameListViewModel.fetchGames(
                    search: searchText,
                    platformId: selectedPlatformId,
                    hasAchievements: achievementFilter.boolValue,
                    orderBy: sortOption.graphqlValue,
                    type: gameTypeFilter.graphqlValue,
                    page: 1
                )
            }
        }
        .onChange(of: sortOption) {
            Task {
                await gameListViewModel.fetchGames(
                    search: searchText,
                    platformId: selectedPlatformId,
                    hasAchievements: achievementFilter.boolValue,
                    orderBy: sortOption.graphqlValue,
                    type: gameTypeFilter.graphqlValue,
                    page: 1
                )
            }
        }
        .onChange(of: gameTypeFilter) {
            Task {
                await gameListViewModel.fetchGames(
                    search: searchText,
                    platformId: selectedPlatformId,
                    hasAchievements: achievementFilter.boolValue,
                    orderBy: sortOption.graphqlValue,
                    type: gameTypeFilter.graphqlValue,
                    page: 1
                )
            }
        }
        .task {
            await gameListViewModel.fetchPlatforms()
            await gameListViewModel.fetchGames(
                search: searchText,
                platformId: selectedPlatformId,
                hasAchievements: achievementFilter.boolValue,
                orderBy: sortOption.graphqlValue,
                type: gameTypeFilter.graphqlValue,
                page: 1
            )
            await leaderboardViewModel.fetchLeaderboard()
            await activityViewModel.fetchActivity()
        }
    }
}

// MARK: - Games Grid Tab

private struct GamesGridTab: View {
    @ObservedObject var viewModel: GameListViewModel
    let filteredGameGroups: [GameGroup]
    let searchText: String
    let selectedPlatformId: String
    let achievementFilter: AchievementFilter
    let sortOption: SortOption
    let gameTypeFilter: GameTypeFilter
    let activeFilterCount: Int
    let onOpenFilters: () -> Void

    @Namespace private var zoomNamespace
    @State private var isNearEnd = false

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
            .tint(Cabinet.brass)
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
                    await viewModel.loadNextPage(
                        search: searchText,
                        platformId: selectedPlatformId,
                        hasAchievements: achievementFilter.boolValue,
                        orderBy: sortOption.graphqlValue,
                        type: gameTypeFilter.graphqlValue
                    )
                }
            }
    }

    var body: some View {
        if viewModel.isLoading && viewModel.games.isEmpty {
            CabinetLoadingView("Loading games...", layout: .grid)
        } else if let error = viewModel.errorMessage, viewModel.games.isEmpty {
            // Only when there is nothing to show: a failed append must never
            // replace a grid the user has already scrolled through
            VStack {
                Spacer()
                Text("Error: \(error)")
                    .foregroundColor(.red)
                Spacer()
            }
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    // Total, not the loaded count - with infinite scroll a
                    // running tally of what happens to be on screen is noise
                    if viewModel.totalCount > 0 {
                        HStack {
                            Text("\(viewModel.totalCount.formatted()) games")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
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
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .glassEffect(.regular, in: .capsule)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(activeFilterCount > 0 ? Color.accentColor : .secondary)
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }

                    // Cover grid using reusable components
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filteredGameGroups) { group in
                            if group.isSingleGame, let game = group.games.first {
                                NavigationLink(
                                    // catalog-port: replaced in Task 4
                                    destination: NotPortedView(title: game.title)
                                        .navigationTransition(.zoom(sourceID: group.id, in: zoomNamespace))
                                ) {
                                    GameCoverWithContextMenu(
                                        gameId: game.id,
                                        gameTitle: game.title,
                                        coverUrl: game.coverUrl,
                                        platformId: game.platform?.id
                                    ) {
                                        EmptyView()
                                    }
                                }
                                .matchedTransitionSource(id: group.id, in: zoomNamespace)
                            } else {
                                NavigationLink(
                                    // catalog-port: replaced in Task 4
                                    destination: NotPortedView(title: group.title)
                                        .navigationTransition(.zoom(sourceID: group.id, in: zoomNamespace))
                                ) {
                                    GameCoverCell(coverUrl: group.coverUrl, title: group.title) {
                                        GroupIndicatorOverlay()
                                    }
                                }
                                .matchedTransitionSource(id: group.id, in: zoomNamespace)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)

                    // Infinite scroll: the grid keeps growing as you reach the
                    // end. Page numbers are meaningless in a 47k-title catalog -
                    // finding a specific game is search's job.
                    // Lives outside the grid at a fixed height so appending a
                    // page never reflows the row the spinner was sitting in.
                    if viewModel.hasNextPage {
                        loadMoreFooter
                    }

                    if !viewModel.hasNextPage && viewModel.totalCount > 0 {
                        Text("\(viewModel.totalCount.formatted()) games")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .padding(.bottom, 16)
                    }
                }
            }
            .contentMargins(.bottom, 100, for: .scrollContent)
        }
    }
}

// MARK: - Pagination Controls



// MARK: - Game Filters Sheet

private struct GameFiltersSheet: View {
    @Environment(\.dismiss) private var dismiss

    let platforms: [Platform]
    @Binding var selectedPlatformId: String
    @Binding var achievementFilter: AchievementFilter
    @Binding var sortOption: SortOption
    @Binding var minAchievementCount: Int
    @Binding var gameTypeFilter: GameTypeFilter

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Platform", selection: $selectedPlatformId) {
                        Text("All Platforms").tag("")
                        ForEach(platforms) { platform in
                            Text(platform.name).tag(platform.id)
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

                    Picker("Min Trophies", selection: $minAchievementCount) {
                        ForEach(MinAchievementOption.allCases) { option in
                            Text(option.title).tag(option.value)
                        }
                    }
                } header: {
                    Text("Filter")
                }

                Section {
                    Picker("Sort By", selection: $sortOption) {
                        ForEach(SortOption.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                } header: {
                    Text("Display")
                }

                Section {
                    Button("Reset Filters") {
                        selectedPlatformId = ""
                        achievementFilter = .all
                        sortOption = .mostAchievements
                        minAchievementCount = 0
                        gameTypeFilter = .all
                    }
                    .foregroundColor(.red)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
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

