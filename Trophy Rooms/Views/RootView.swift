import SharedAccount
import SwiftUI
import PostHog

enum AppTab: Hashable {
    case home
    case trophies
    case library
    case collection
    case search
}

struct RootView: View {
    @State private var selectedTab: AppTab = .home
    @StateObject private var adminViewModel = AdminViewModel()
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var adminPresentationContext: AdminPresentationContext
    @State private var showingAccountMenu = false

    var body: some View {
        // A row of its own above the tabs: their nav bars ignore a safeAreaInset, so it covered them
        VStack(spacing: 0) {
            if authManager.isSignedIn, adminViewModel.currentUser?.suspendedAt != nil {
                SuspensionBanner(reason: adminViewModel.currentUser?.suspensionReason) { showingAccountMenu = true }
            }
            tabs
        }
        // The account menu holds Delete account
        .sheet(isPresented: $showingAccountMenu) {
            UserMenuSheet()
        }
        // Last, so the dashboard sheet (and the Game screens it pushes) has it too
        .environmentObject(adminViewModel)
        .environment(\.toastColors, ToastColors(
            text: Theme.text, secondaryText: Theme.text2, card: Theme.surface, error: Theme.destructive, link: Theme.text
        ))
    }

    private var tabs: some View {
        // Each tab is keyed to the signed-in user: when the account changes,
        // its screens and view models are rebuilt from scratch, so nothing the
        // previous account loaded (library, collection, ownership on detail
        // pages) stays in memory for the next one.
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                NavigationStack {
                    HomeView()
                        .postHogScreenView("Home")
                        .background(Theme.bg.ignoresSafeArea())
                        .routeDestinations()
                        .accountNotice()
                }
                .id(authManager.userId)
            }

            Tab("Trophy Room", systemImage: "trophy.fill", value: .trophies) {
                NavigationStack {
                    TrophyRoomView()
                        .postHogScreenView("Trophy Room")
                        .background(Theme.bg.ignoresSafeArea())
                        .routeDestinations()
                        .accountNotice()
                }
                .id(authManager.userId)
            }

            Tab("Library", systemImage: "books.vertical.fill", value: .library) {
                NavigationStack {
                    LibraryView()
                        .postHogScreenView("Library")
                        .background(Theme.bg.ignoresSafeArea())
                        .routeDestinations()
                        .accountNotice()
                }
                .id(authManager.userId)
            }

            Tab("Collection", systemImage: "square.grid.2x2.fill", value: .collection) {
                NavigationStack {
                    CollectionView()
                        .postHogScreenView("Collection")
                        .background(Theme.bg.ignoresSafeArea())
                        .routeDestinations()
                        .accountNotice()
                }
                .id(authManager.userId)
            }

            Tab("Search", systemImage: "magnifyingglass", value: .search, role: searchTabRole) {
                GlobalSearchSheet()
                    .postHogScreenView("Search")
                    .background(Theme.bg.ignoresSafeArea())
                    .id(authManager.userId)
            }
        }
        // Sidebar on iPad, floating tab bar on iPhone
        .tabViewStyle(.sidebarAdaptable)
        // Shrunk, the bar is the current tab's icon beside the search button: on Search, the same icon twice
        .tabBarMinimizeBehavior(selectedTab == .search ? .never : .onScrollDown)
        // iOS picked the hard top edge (a frosted band with a dividing line) on some screens,
        // the Game page and Home among them. Every scroll view below, sheets included, asks
        // for the native soft one instead: content fades out under the clear bar.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .task {
            await adminViewModel.checkAdminStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: .init("AuthUserDidChange"))) { _ in
            Task {
                await adminViewModel.checkAdminStatus()
                }
        }
        .sheet(isPresented: $adminPresentationContext.isShowingDashboard) {
            NavigationStack {
                AdminDashboardView()
            }
        }
    }
}

/// The role that sets Search apart as the round button at the tab bar's trailing end, like Apple
/// Music's. iOS 26 does that for a `.search` tab; iOS 27 keeps `.search` tabs in the bar and gives
/// the round button to the one `.prominent` tab instead
private var searchTabRole: TabRole {
    if #available(iOS 27, *) { .prominent } else { .search }
}

// MARK: - Global Search View

private struct GlobalSearchSheet: View {
    @StateObject private var viewModel = GlobalSearchViewModel()
    @State private var searchText = ""

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        NavigationStack {
            Group {
                if trimmedQuery.count >= 2 {
                    SearchResultsView(viewModel: viewModel, query: trimmedQuery)
                } else if viewModel.isLoadingRandomGames {
                    CabinetLoadingView("Loading games", layout: .covers)
                } else {
                    ScrollView {
                        GameCoverGrid(games: viewModel.randomGames)
                    }
                    // A new set starts at the top
                    .id(viewModel.randomGames.first?.id)
                }
            }
            .background(Theme.bg)
            .screenTitle("Search")
            // Always shown: it scrolled away with the covers, and stayed away when a new set came in
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Games, products, DLC")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .routeDestinations()
            .accountNotice()
        }
        .task {
            if viewModel.randomGames.isEmpty { await viewModel.loadRandomGames() }
        }
        // On the way out, so every visit opens on games you haven't seen, already loaded
        .onDisappear {
            Task { await viewModel.loadRandomGames() }
        }
        .onChange(of: searchText) {
            Task {
                if trimmedQuery.count >= 2 {
                    await viewModel.search(query: searchText)
                } else {
                    viewModel.clearResults()
                }
            }
        }
    }
}

private struct SearchResultsView: View {
    @ObservedObject var viewModel: GlobalSearchViewModel
    let query: String

    private var gameItems: [GlobalSearchItem] {
        viewModel.items.filter { $0.type == .GAME || $0.type == .RELEASE }
    }

    private var productItems: [GlobalSearchItem] {
        viewModel.items.filter { $0.type == .PRODUCT }
    }

    private var dlcItems: [GlobalSearchItem] {
        viewModel.items.filter { $0.type == .DLC }
    }

    var body: some View {
        Group {
            if viewModel.isLoading && !viewModel.hasResults {
                CabinetLoadingView("Searching")
            } else if let error = viewModel.errorMessage, !viewModel.hasResults {
                ErrorStateView(error) {
                    Task { await viewModel.search(query: query) }
                }
            } else if !viewModel.hasResults && !viewModel.isLoading {
                EmptyStateView(icon: .search, title: "No results found for “\(query)”")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 32) {
                        resultSection("Games", gameItems)
                        resultSection("Products", productItems)
                        resultSection("DLC", dlcItems)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    /// A heading with its count on the same row, then hairline rows; nothing
    /// when there are no items
    @ViewBuilder
    private func resultSection(_ title: String, _ items: [GlobalSearchItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SearchSectionHeader(title: title, count: items.count)
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Hairline()
                    }
                    if let route = item.route {
                        NavigationLink(value: route) {
                            SearchItemRow(item: item)
                        }
                        .buttonStyle(.plain)
                    } else {
                        SearchItemRow(item: item)
                    }
                }
            }
        }
    }
}

private struct SearchSectionHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(Theme.display(22, relativeTo: .title2))
                .foregroundStyle(Theme.text)
            Text("\(count)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.text3)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct SearchItemRow: View {
    let item: GlobalSearchItem

    var body: some View {
        HStack(spacing: 12) {
            GameCoverCell(coverUrl: item.coverUrl, title: item.title)
                .frame(width: 48)
                // The title next to it already says the name
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)

                if let slugs = item.platformSlugs, !slugs.isEmpty {
                    // Platform icons stay compact where name lists would truncate
                    HStack(spacing: 5) {
                        if let typeLabel = item.typeLabel {
                            Text(typeLabel)
                                .font(.caption)
                                .foregroundStyle(Theme.text2)
                        }
                        ForEach(slugs, id: \.self) { slug in
                            PlatformIcon(slug: slug, size: 16)
                        }
                        if let year = item.releaseYear {
                            Text(verbatim: "\(year)")
                                .padding(.leading, 4)
                                .font(.caption)
                                .foregroundStyle(Theme.text2)
                        }
                    }
                } else if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.text3)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
