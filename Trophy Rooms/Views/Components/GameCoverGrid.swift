import SwiftUI
import Combine

// MARK: - Game Cover Cell

/// A reusable game cover cell with optional overlay badges and context menu support.
/// A missing or failed cover shows `GameCoverPlaceholder`, the title's first letter.
struct GameCoverCell<Overlay: View>: View {
    let coverUrl: String?
    let title: String
    let aspectRatio: CGFloat
    let cornerRadius: CGFloat
    let overlay: () -> Overlay

    init(
        coverUrl: String?,
        title: String,
        aspectRatio: CGFloat = 3/4,
        cornerRadius: CGFloat = 4,
        @ViewBuilder overlay: @escaping () -> Overlay = { EmptyView() }
    ) {
        self.coverUrl = coverUrl
        self.title = title
        self.aspectRatio = aspectRatio
        self.cornerRadius = cornerRadius
        self.overlay = overlay
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // The slot sets the size and the image fills it (see CachedImage)
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                RemoteImage(url: coverUrl) { GameCoverPlaceholder(title: title) }
            }
            .clipShape(shape)
            // A faint ring so dark art doesn't melt into the background
            .overlay(shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
            .contentShape(Rectangle())
            .accessibilityLabel(title)
            .overlay(
                overlay()
                    // These chips sit on artwork whose size is fixed by the grid,
                    // so they cannot grow without end - at AX5 the group indicator
                    // covered a third of the cover. They still scale, just within
                    // a ceiling, and everything they convey is also on the detail
                    // screen and read aloud by the labels below.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            )
            // The cell draws cover art and nothing else - `title` is passed in but
            // never rendered - so without this the grid is a wall of unlabelled
            // images to VoiceOver. Combining folds the overlay badges (status,
            // region, group) into one announcement after the title.
            .accessibilityElement(children: .combine)
    }
}

// MARK: - Game Cover Placeholder

/// The cover slot with no art: the title's first letter in the display font
struct GameCoverPlaceholder: View {
    let title: String
    /// Kept so callers compile; the letter replaced the icon
    var icon: String = "gamecontroller"

    var body: some View {
        Rectangle()
            .fill(Theme.surface)
            .overlay(
                Text(title.first.map { String($0).uppercased() } ?? "")
                    .font(Theme.display(28, relativeTo: .title))
                    .foregroundStyle(Theme.text2)
                    // Shrinks to fit the small covers in rows at large text sizes
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .padding(2)
                    .accessibilityHidden(true)
            )
    }
}

// MARK: - Game Cover Grid

/// A reusable grid component for displaying game covers
struct GameCoverGridLayout: View {
    let columns: [GridItem]

    init(spacing: CGFloat = 12) {
        self.columns = GameCoverGridLayout.columns(spacing: spacing)
    }

    var body: some View {
        // This is just a configuration holder - use the static method
        EmptyView()
    }

    /// Adaptive columns: about three across on iPhone widths, scaling up
    /// naturally on iPad without per-screen column counts.
    static func columns(spacing: CGFloat = 12) -> [GridItem] {
        [GridItem(.adaptive(minimum: 105, maximum: 160), spacing: spacing, alignment: .top)]
    }
}

/// Covers alone, each opening its game: Home's catalog, and Search before you type
struct GameCoverGrid: View {
    let games: [BrowseGame]

    var body: some View {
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
}

// MARK: - Platform Section Header for Grids

struct PlatformGridSectionHeader: View {
    let name: String?
    let slug: String?
    let count: Int
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            PlatformHeaderLabel(name: name, slug: slug, count: count, isExpanded: isExpanded)
                .padding(.horizontal)
                .background(Theme.bg)
        }
        .buttonStyle(.plain)
    }
}
