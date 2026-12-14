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
        .centeredOnScreen()
    }
}

extension View {
    /// For scroll content that is a header over a zero state: take the scroll view's visible height
    /// (less safe area and content margins), so the zero state fills what's left under the header and
    /// centers there. Leave it off while the content is rows, which must scroll.
    @ViewBuilder func fillsScrollView(when fill: Bool) -> some View {
        if fill { containerRelativeFrame(.vertical, alignment: .top) } else { self }
    }

    /// Fills the space it's given and moves this view's content to the exact middle of the screen,
    /// as far as that space allows, so a zero state sits at the same height on every screen whatever
    /// bars, search fields or headers surround it.
    func centeredOnScreen() -> some View { modifier(ScreenCentered()) }
}

struct ScreenCentered: ViewModifier {
    @State private var contentHeight: CGFloat = 0
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            // An offset moves the drawing only, so neither measurement feeds back into the other
            .offset(y: Self.shift(frame: frame, contentHeight: contentHeight, windowHeight: windowHeight))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
    }

    /// `.global` is the window's space. shortcut: the key window's height, so with two of the app's
    /// windows side by side on iPad the other one may be measured; pass the scene's window down if that matters
    private var windowHeight: CGFloat {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.bounds.height ?? 0
    }

    /// How far to move content of `contentHeight`, laid out centered in `frame`, so its middle sits at
    /// the window's middle without leaving `frame`
    static func shift(frame: CGRect, contentHeight: CGFloat, windowHeight: CGFloat) -> CGFloat {
        guard windowHeight > 0, contentHeight > 0, contentHeight < frame.height else { return 0 }
        let half = contentHeight / 2
        let middle = min(max(windowHeight / 2, frame.minY + half), frame.maxY - half)
        return middle - frame.midY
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
