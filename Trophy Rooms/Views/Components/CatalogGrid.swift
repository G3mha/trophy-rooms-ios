import SwiftUI

/// The catalog as a wall of covers that grows as you near its end, under whatever its page puts
/// above it. Home and Search are both this.
struct CatalogGrid<Header: View, Empty: View>: View {
    @ObservedObject var viewModel: GameBrowseViewModel
    let games: [BrowseGame]
    let filters: BrowseFilters
    let skeleton: CabinetLoadingView.Layout
    @ViewBuilder let header: Header
    @ViewBuilder let empty: Empty

    var body: some View {
        if viewModel.isLoading && viewModel.games.isEmpty {
            CabinetLoadingView("Loading games", layout: skeleton)
        } else if let error = viewModel.errorMessage, viewModel.games.isEmpty {
            // Only when there is nothing to show: a failed append never
            // replaces a grid the user has already scrolled through
            ErrorStateView(error) { Task { await viewModel.reload(filters) } }
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    header

                    if games.isEmpty {
                        empty
                    } else {
                        LazyVGrid(columns: GameCoverGridLayout.columns(), spacing: 12) {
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
                        LoadMoreFooter(viewModel: viewModel, filters: filters)
                    }
                }
                .fillsScrollView(when: games.isEmpty)
            }
            .contentMargins(.bottom, 100, for: .scrollContent)
            // Another list starts at the top
            .id(viewModel.games.first?.id)
        }
    }
}

/// Sits below the grid; scrolling near it loads the next page.
///
/// The plain VStack builds this footer up front, so .onAppear and .task
/// fire even when it is far below the fold - keyed on the row count
/// alone, every append triggered the next one until the whole catalog
/// had loaded. Loading is gated on scroll visibility instead, and
/// re-checked whenever a page lands in case the new rows didn't fill the
/// screen.
private struct LoadMoreFooter: View {
    @ObservedObject var viewModel: GameBrowseViewModel
    let filters: BrowseFilters

    @State private var isNearEnd = false

    /// How far above the footer scrolling starts the next fetch
    private static let prefetchDistance: CGFloat = 600

    private struct PageTrigger: Equatable {
        let isNearEnd: Bool
        let listVersion: Int
    }

    var body: some View {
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
}
