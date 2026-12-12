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
                    .accessibilityHidden(true)
            )
    }
}

// MARK: - Overlay Badges

/// The one chip every cover overlay uses: neutral, never colored, so the
/// symbol and the VoiceOver label carry the meaning.
private struct CoverChip<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Theme.bg.opacity(0.8), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .padding(4)
    }
}

/// Group indicator badge (top-right corner)
struct GroupIndicatorOverlay: View {
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            HStack {
                Spacer()
                CoverChip {
                    Image(systemName: "square.stack.fill")
                        .font(.system(size: chip, weight: .semibold))
                }
            }
            Spacer()
        }
        .accessibilityElement()
        .accessibilityLabel("Multiple editions")
    }
}

/// Status overlay badge for library items (top-right corner)
struct StatusOverlayBadge: View {
    let status: GameStatus
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            HStack {
                Spacer()
                CoverChip {
                    Image(systemName: status.iconName)
                        .font(.system(size: chip, weight: .bold))
                }
            }
            Spacer()
        }
        // Icon only, no text: the status has to reach VoiceOver some other way.
        .accessibilityElement()
        .accessibilityLabel(status.displayName)
    }

    var statusColor: Color { Theme.text2 }
}

/// Region overlay badge for collection items (top-left corner)
struct RegionOverlayBadge: View {
    let region: GameRegion
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            HStack {
                CoverChip {
                    Text(region.shortName)
                        .font(.system(size: chip, weight: .bold))
                }
                Spacer()
            }
            Spacer()
        }
        .accessibilityElement()
        .accessibilityLabel(region.displayName)
    }

    var regionColor: Color { Theme.text2 }
}

/// Badge color per collector condition
extension CollectionCondition {
    var badgeColor: Color { self == .noGame ? Theme.destructive : Theme.text2 }

    /// The tag spelled out for VoiceOver ("CIB" is read letter by letter)
    var spokenLabel: String? {
        switch self {
        case .cib: return "Complete in box"
        default: return label
        }
    }
}

/// Condition indicators overlay for collection items (bottom-left):
/// the collector tag (CIB, Loose, Sealed, ...) plus component icons
struct CollectionConditionOverlay: View {
    let condition: CollectionCondition
    let hasDisc: Bool
    let hasBox: Bool
    let hasManual: Bool
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    private var showsParts: Bool {
        condition != .sealed && condition != .digital && (hasDisc || hasBox || hasManual)
    }

    var body: some View {
        if condition.label != nil || showsParts {
            VStack {
                Spacer()
                HStack {
                    CoverChip {
                        HStack(spacing: 3) {
                            if let label = condition.label {
                                Text(label)
                                    .font(.system(size: chip * 0.9, weight: .bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .accessibilityLabel(condition.spokenLabel ?? label)
                            }
                            if showsParts {
                                if hasDisc { conditionIcon("opticaldisc", label: "Has disc") }
                                if hasBox { conditionIcon("shippingbox.fill", label: "Has box") }
                                if hasManual { conditionIcon("book.closed.fill", label: "Has manual") }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func conditionIcon(_ name: String, label: String) -> some View {
        Image(systemName: name)
            .font(.system(size: chip))
            .accessibilityLabel(label)
    }
}

/// Priority overlay badge for buylist items (top-right corner)
struct PriorityOverlayBadge: View {
    let priority: BuylistPriority
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            HStack {
                Spacer()
                CoverChip {
                    Text(priorityMarker)
                        .font(.system(size: chip, weight: .bold))
                }
            }
            Spacer()
        }
        // The marker is punctuation ("!!!"), which VoiceOver reads literally
        // or skips entirely - name the priority instead.
        .accessibilityElement()
        .accessibilityLabel("\(priority.displayName) priority")
    }

    var priorityMarker: String {
        switch priority {
        case .HIGH: return "!!!"
        case .MEDIUM: return "!!"
        case .LOW: return "!"
        }
    }

    var priorityColor: Color { priority == .HIGH ? Theme.destructive : Theme.text2 }
}

/// Item type overlay badge for buylist items (top-left corner)
struct ItemTypeOverlayBadge: View {
    let itemType: BuylistItemType
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            HStack {
                CoverChip {
                    Image(systemName: itemType.iconName)
                        .font(.system(size: chip, weight: .bold))
                }
                Spacer()
            }
            Spacer()
        }
        .accessibilityElement()
        .accessibilityLabel(itemType.displayName)
    }

    var itemTypeColor: Color { Theme.text2 }
}

/// Condition overlay badge for sell list items (top-right corner)
struct ConditionOverlayBadge: View {
    let condition: ItemCondition
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            HStack {
                Spacer()
                CoverChip {
                    Text(condition.shortName)
                        .font(.system(size: chip, weight: .bold))
                }
            }
            Spacer()
        }
        // "NM"/"VG" get spelled out letter by letter; say the full grade.
        .accessibilityElement()
        .accessibilityLabel(condition.displayName)
    }

    var conditionColor: Color { condition == .FAIR ? Theme.destructive : Theme.text2 }
}

/// Sold status overlay for sell list items (bottom)
struct SoldStatusOverlay: View {
    let isSold: Bool
    let price: Double?
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        if isSold {
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    CoverChip {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: chip))
                            Text("Sold")
                                .font(.system(size: chip, weight: .bold))
                            if let price = price {
                                Text(String(format: "$%.0f", price))
                                    .font(.system(size: chip, weight: .semibold))
                            }
                        }
                    }
                    Spacer()
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Price overlay for sell list items (bottom-left)
struct PriceOverlay: View {
    let price: Double
    @ScaledMetric(relativeTo: .caption2) private var chip: CGFloat = 10

    var body: some View {
        VStack {
            Spacer()
            HStack {
                CoverChip {
                    Text(String(format: "$%.0f", price))
                        .font(.system(size: chip, weight: .bold))
                }
                Spacer()
            }
        }
    }
}

// MARK: - Game Cover with Context Menu

/// A game cover cell with built-in context menu support
struct GameCoverWithContextMenu<Overlay: View>: View {
    let gameId: String
    let gameTitle: String
    let coverUrl: String?
    let platformId: String?
    let overlay: () -> Overlay

    init(
        gameId: String,
        gameTitle: String,
        coverUrl: String?,
        platformId: String? = nil,
        @ViewBuilder overlay: @escaping () -> Overlay = { EmptyView() }
    ) {
        self.gameId = gameId
        self.gameTitle = gameTitle
        self.coverUrl = coverUrl
        self.platformId = platformId
        self.overlay = overlay
    }

    var body: some View {
        SimpleGameContextMenu(
            gameId: gameId,
            gameTitle: gameTitle,
            platformId: platformId
        ) {
            GameCoverCell(coverUrl: coverUrl, title: gameTitle, overlay: overlay)
        }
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
        [GridItem(.adaptive(minimum: 105, maximum: 160), spacing: spacing)]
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
            HStack {
                if let slug = slug {
                    PlatformIcon(slug: slug, size: 20)
                }
                Text(name ?? "Other")
                    .font(.headline)
                    .fontWeight(.semibold)
                Text("(\(count))")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Theme.bg)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Grouped Game Cover Grid

/// A grid that supports grouping by platform with expandable sections
struct GroupedGameCoverGrid<Item: Identifiable, Overlay: View>: View {
    let groups: [(platform: Platform?, items: [Item])]
    let expandedSections: ExpandedSectionsState
    let columns: [GridItem]
    let gameId: (Item) -> String
    let gameTitle: (Item) -> String
    let coverUrl: (Item) -> String?
    let platformId: (Item) -> String?
    let destination: (Item) -> AnyView
    let overlay: (Item) -> Overlay

    init(
        groups: [(platform: Platform?, items: [Item])],
        expandedSections: ExpandedSectionsState,
        columnCount: Int = 3,
        gameId: @escaping (Item) -> String,
        gameTitle: @escaping (Item) -> String,
        coverUrl: @escaping (Item) -> String?,
        platformId: @escaping (Item) -> String? = { _ in nil },
        destination: @escaping (Item) -> AnyView,
        @ViewBuilder overlay: @escaping (Item) -> Overlay
    ) {
        self.groups = groups
        self.expandedSections = expandedSections
        self.columns = GameCoverGridLayout.columns()
        self.gameId = gameId
        self.gameTitle = gameTitle
        self.coverUrl = coverUrl
        self.platformId = platformId
        self.destination = destination
        self.overlay = overlay
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    let sectionId = group.platform?.id ?? "other"

                    Section {
                        if expandedSections.isExpanded(sectionId) {
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(group.items) { item in
                                    NavigationLink(destination: destination(item)) {
                                        GameCoverWithContextMenu(
                                            gameId: gameId(item),
                                            gameTitle: gameTitle(item),
                                            coverUrl: coverUrl(item),
                                            platformId: platformId(item)
                                        ) {
                                            overlay(item)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                        }
                    } header: {
                        PlatformGridSectionHeader(
                            name: group.platform?.name,
                            slug: group.platform?.slug,
                            count: group.items.count,
                            isExpanded: expandedSections.isExpanded(sectionId),
                            onToggle: { expandedSections.toggle(sectionId) }
                        )
                    }
                }
            }
        }
        .onAppear {
            let ids = groups.map { $0.platform?.id ?? "other" }
            expandedSections.expandAll(ids)
        }
    }
}

// MARK: - Flat Game Cover Grid (no grouping)

struct FlatGameCoverGrid<Item: Identifiable, Overlay: View>: View {
    let items: [Item]
    let columns: [GridItem]
    let gameId: (Item) -> String
    let gameTitle: (Item) -> String
    let coverUrl: (Item) -> String?
    let platformId: (Item) -> String?
    let destination: (Item) -> AnyView
    let overlay: (Item) -> Overlay

    init(
        items: [Item],
        columnCount: Int = 3,
        gameId: @escaping (Item) -> String,
        gameTitle: @escaping (Item) -> String,
        coverUrl: @escaping (Item) -> String?,
        platformId: @escaping (Item) -> String? = { _ in nil },
        destination: @escaping (Item) -> AnyView,
        @ViewBuilder overlay: @escaping (Item) -> Overlay
    ) {
        self.items = items
        self.columns = GameCoverGridLayout.columns()
        self.gameId = gameId
        self.gameTitle = gameTitle
        self.coverUrl = coverUrl
        self.platformId = platformId
        self.destination = destination
        self.overlay = overlay
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(items) { item in
                    NavigationLink(destination: destination(item)) {
                        GameCoverWithContextMenu(
                            gameId: gameId(item),
                            gameTitle: gameTitle(item),
                            coverUrl: coverUrl(item),
                            platformId: platformId(item)
                        ) {
                            overlay(item)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
    }
}

// MARK: - GameRegion Extension

extension GameRegion {
    var shortName: String {
        switch self {
        case .NTSC_U: return "US"
        case .PAL: return "EU"
        case .NTSC_J: return "JP"
        case .OTHER: return "?"
        }
    }
}
