import SwiftUI

/// A generic badge component with consistent styling
/// Used as the base for all type-specific badges
struct TypeBadge: View {
    let text: String
    let icon: String?
    let color: Color
    let style: BadgeStyle

    enum BadgeStyle {
        case filled
        case tinted
    }

    init(
        _ text: String,
        icon: String? = nil,
        color: Color,
        style: BadgeStyle = .tinted
    ) {
        self.text = text
        self.icon = icon
        self.color = color
        self.style = style
    }

    /// Delegates to `Tag`, so every type-specific badge is plain `text2` text.
    /// `color` and `style` are kept so callers compile, and are ignored.
    var body: some View {
        Tag(text, icon: icon, tint: color)
    }
}

// MARK: - Protocol for Badge Types

protocol BadgeType {
    var displayName: String { get }
    var badgeColor: Color { get }
    var badgeIcon: String? { get }
}

extension BadgeType {
    var badgeIcon: String? { nil }
}

#Preview("Tinted Style") {
    HStack {
        TypeBadge("DLC", color: Theme.text2)
        TypeBadge("Expansion", color: Theme.text2)
        TypeBadge("Free", color: Theme.text2)
    }
    .padding()
}

#Preview("Filled Style") {
    HStack {
        TypeBadge("DLC", color: Theme.text2, style: .filled)
        TypeBadge("Expansion", color: Theme.text2, style: .filled)
        TypeBadge("Free", color: Theme.text2, style: .filled)
    }
    .padding()
}

#Preview("With Icons") {
    HStack {
        TypeBadge("Playing", icon: "play.circle", color: Theme.text2)
        TypeBadge("Completed", icon: "checkmark.circle", color: Theme.text2)
        TypeBadge("PS5", icon: "gamecontroller", color: Theme.text2)
    }
    .padding()
}
