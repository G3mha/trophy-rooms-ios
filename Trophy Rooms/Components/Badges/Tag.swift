import SwiftUI

/// The app's single tag treatment: plain `text2` text with an optional
/// SF Symbol. No capsule, no fill and no color, because categories are never
/// colored. `tint` and `style` stay so callers compile, and are ignored.
/// Over cover art, use the overlay chips in GameCoverGrid instead.
struct Tag: View {
    enum Style {
        /// Default: on a card or the canvas
        case standard
        /// Was a dark-backed variant for cover art; now drawn like `.standard`
        case overlay
    }

    let text: String
    let icon: String?
    let tint: Color
    let style: Style

    init(
        _ text: String,
        icon: String? = nil,
        tint: Color = Theme.text2,
        style: Style = .standard
    ) {
        self.text = text
        self.icon = icon
        self.tint = tint
        self.style = style
    }

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .imageScale(.small)
            }
            Text(text)
                .lineLimit(1)
        }
        .font(.caption)
        .foregroundStyle(Theme.text2)
        .fixedSize()
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 12) {
            Tag("Default")
            Tag("Collection")
            Tag("Official", icon: "rosette")
        }
        HStack(spacing: 12) {
            Tag("NTSC-U", icon: "globe")
            Tag("Near mint")
            Tag("High")
        }
    }
    .padding(40)
    .background(Theme.bg)
}
