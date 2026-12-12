import SwiftUI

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
    @EnvironmentObject private var inlineAdminContext: InlineAdminContext
    @EnvironmentObject private var adminPresentationContext: AdminPresentationContext

    var body: some View {
        // Each tab is keyed to the signed-in user: when the account changes,
        // its screens and view models are rebuilt from scratch, so nothing the
        // previous account loaded (library, collection, ownership on detail
        // pages) stays in memory for the next one.
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                NavigationStack {
                    HomeView()
                        .cabinetCanvas()
                        .routeDestinations()
                }
                .id(authManager.userId)
            }

            Tab("Trophy Room", systemImage: "trophy.fill", value: .trophies) {
                NavigationStack {
                    TrophyRoomView()
                        .cabinetCanvas()
                        .routeDestinations()
                }
                .id(authManager.userId)
            }

            Tab("Library", systemImage: "books.vertical.fill", value: .library) {
                NavigationStack {
                    LibraryView()
                        .cabinetCanvas()
                        .routeDestinations()
                }
                .id(authManager.userId)
            }

            Tab("Collection", systemImage: "square.grid.2x2.fill", value: .collection) {
                NavigationStack {
                    CollectionView()
                        .cabinetCanvas()
                        .routeDestinations()
                }
                .id(authManager.userId)
            }

            Tab("Search", systemImage: "magnifyingglass", value: .search, role: .search) {
                GlobalSearchSheet()
                    .cabinetCanvas()
                    .id(authManager.userId)
            }
        }
        // Sidebar on iPad, floating tab bar on iPhone
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .environmentObject(adminViewModel)
        .onAppear {
            inlineAdminContext.adminViewModel = adminViewModel
        }
        .task {
            await adminViewModel.checkAdminStatus()
            inlineAdminContext.adminViewModel = adminViewModel
        }
        .onReceive(NotificationCenter.default.publisher(for: .init("AuthUserDidChange"))) { _ in
            Task {
                await adminViewModel.checkAdminStatus()
                inlineAdminContext.adminViewModel = adminViewModel
            }
        }
        .sheet(isPresented: $adminPresentationContext.isShowingDashboard) {
            NavigationStack {
                AdminDashboardView()
            }
        }
    }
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
                } else {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "Search Trophy Rooms",
                        subtitle: "Find games, bundles, and DLCs"
                    )
                }
            }
            .background(Theme.bg)
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search games, users, platforms...")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .routeDestinations()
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

    @Namespace private var zoomNamespace

    var gameItems: [GlobalSearchItem] {
        viewModel.items.filter { $0.type == .GAME }
    }

    var bundleItems: [GlobalSearchItem] {
        viewModel.items.filter { $0.type == .BUNDLE }
    }

    var dlcItems: [GlobalSearchItem] {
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
                ContentUnavailableView.search(text: query)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 32) {
                        resultSection("Games", gameItems) { item in
                            // catalog-port: replaced in Task 4
                            NotPortedView(title: item.title)
                        }
                        resultSection("Bundles", bundleItems) { item in
                            BundleDetailView(bundleId: item.id)
                        }
                        resultSection("DLCs", dlcItems) { item in
                            DLCDetailView(dlcId: item.id)
                        }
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
    private func resultSection<Destination: View>(
        _ title: String,
        _ items: [GlobalSearchItem],
        @ViewBuilder destination: @escaping (GlobalSearchItem) -> Destination
    ) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SearchSectionHeader(title: title, count: items.count)
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Hairline()
                    }
                    NavigationLink(
                        destination: destination(item)
                            .navigationTransition(.zoom(sourceID: item.id, in: zoomNamespace))
                    ) {
                        SearchItemRow(item: item)
                    }
                    .matchedTransitionSource(id: item.id, in: zoomNamespace)
                    .buttonStyle(.plain)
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
                            Text(verbatim: "· \(year)")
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
