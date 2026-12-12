import SwiftUI

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String?
    let actionTitle: String?
    let action: (() -> Void)?

    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 32

    init(
        icon: String,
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
            Image(systemName: icon)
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

#Preview("With Action") {
    EmptyStateView(
        icon: "books.vertical",
        title: "Your library is empty",
        subtitle: "Browse games and add them to your library",
        actionTitle: "Browse games",
        action: {}
    )
}

#Preview("Without Action") {
    EmptyStateView(
        icon: "magnifyingglass",
        title: "No results found",
        subtitle: "Try a different search term"
    )
}
