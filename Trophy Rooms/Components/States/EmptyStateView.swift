import SwiftUI

/// The app's one zero state. Icons and copy follow the web's `EmptyState` so a screen reads the same on both.
struct EmptyStateView: View {
    let icon: Icon
    let title: String
    let subtitle: String?
    let actionTitle: String?
    let action: (() -> Void)?

    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 32

    init(
        icon: Icon,
        title: String,
        subtitle: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon.rawValue)
                .font(.system(size: iconSize))
                .foregroundStyle(Theme.text3)
                .padding(.bottom, 8)
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)

            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
                    .multilineTextAlignment(.center)
            }

            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(.secondary)
                    .padding(.top, 16)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    /// For scroll content that is a header over a zero state: take the scroll view's visible height
    /// (less safe area and content margins), so the zero state fills what's left under the header and
    /// centers there. Leave it off while the content is rows, which must scroll.
    @ViewBuilder func fillsScrollView(when fill: Bool) -> some View {
        if fill { containerRelativeFrame(.vertical, alignment: .top) } else { self }
    }
}

extension EmptyStateView {
    /// Named after the Lucide icon the web shows for the same state; the raw value is its SF Symbol.
    enum Icon: String {
        case bookmark = "bookmark"
        case ban = "nosign"
        case calendarClock = "calendar.badge.clock"
        case checkCircle = "checkmark.circle"
        case flag = "flag"
        case gamepad = "gamecontroller"
        case inbox = "tray"
        case layers = "square.3.layers.3d"
        case library = "books.vertical"
        case link = "link"
        case lock = "lock"
        case medal = "medal"
        case package = "shippingbox"
        case pause = "pause"
        case puzzle = "puzzlepiece.extension"
        case search = "magnifyingglass"
        case shoppingCart = "cart"
        case tag = "tag"
        case trophy = "trophy"
        case user = "person"
        case users = "person.2"
        case x = "xmark"
        case zap = "bolt"
    }
}

extension RunStatus {
    /// The web's RUN_STATUS icon
    var emptyStateIcon: EmptyStateView.Icon {
        switch self {
        case .BACKLOG: return .bookmark
        case .PLAYING: return .gamepad
        case .PAUSED: return .pause
        case .COMPLETED: return .checkCircle
        case .DROPPED: return .x
        }
    }
}

extension LeaderboardType {
    /// The web's leaderboard tab icon
    var emptyStateIcon: EmptyStateView.Icon {
        switch self {
        case .trophies: return .trophy
        case .achievements: return .medal
        case .games: return .gamepad
        case .fastest: return .zap
        }
    }
}

#Preview("With Action") {
    EmptyStateView(
        icon: .library,
        title: "Your library is empty",
        subtitle: "Browse games and add them to your library to track your gaming journey.",
        actionTitle: "Browse games",
        action: {}
    )
}

#Preview("Without Action") {
    EmptyStateView(icon: .search, title: "No results found for “zelda”")
}
