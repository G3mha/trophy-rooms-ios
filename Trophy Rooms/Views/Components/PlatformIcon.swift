import SwiftUI

/// A platform's logo, bundled in the app (`Assets.xcassets/Platforms`, vector PDFs made from the
/// web's SVGs), so it shows at once and offline. `name` is its VoiceOver label: leave it out when
/// text beside the icon already names the platform. A platform without a logo shows its name
/// instead, so it never silently drops out.
struct PlatformIcon: View {
    let slug: String
    var name: String?
    var size: CGFloat

    init(slug: String, name: String? = nil, size: CGFloat = 16) {
        self.slug = slug
        self.name = name
        self.size = size
    }

    var body: some View {
        // "-logo" ends the name: Xcode's generated image names drop a trailing "color", which made
        // "platform-game-boy-color" and "platform-game-boy" the same name
        let asset = "platform-\(slug)-logo"
        if UIImage(named: asset) != nil {
            Image(asset)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityLabel(name ?? "")
                .accessibilityHidden(name == nil)
        } else if let name {
            Text(name)
        }
    }
}

/// Platform logos in place of their names, once each, for a card or a row. Each is named for
/// VoiceOver.
struct PlatformIcons: View {
    let platforms: [Platform]
    var size: CGFloat = 16

    private var unique: [Platform] {
        var seen = Set<String>()
        return platforms.filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(unique) { platform in
                PlatformIcon(slug: platform.slug ?? "", name: platform.name, size: size)
            }
        }
    }
}

extension View {
    /// Platform logos beside this title, as the web shows them: after it in a row, or before it
    /// (`leading`) on a cover card. They sit on the title's first line when it wraps.
    @ViewBuilder
    func platformIcons(_ platforms: [Platform], leading: Bool = false) -> some View {
        if platforms.isEmpty {
            self
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if leading { PlatformIcons(platforms: platforms).onFirstLine() }
                self
                if !leading { PlatformIcons(platforms: platforms).onFirstLine() }
            }
        }
    }
}

private extension View {
    /// The logos' middle about half a capital's height above the title's first baseline, which
    /// centers them on that line for the caption to subheadline sizes our titles use
    func onFirstLine() -> some View {
        alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
    }
}

#Preview {
    HStack(spacing: 16) {
        PlatformIcon(slug: "switch", name: "Nintendo Switch", size: 24)
        PlatformIcon(slug: "ps5", name: "PlayStation 5", size: 24)
        PlatformIcon(slug: "xbox-series", name: "Xbox Series X|S", size: 24)
        PlatformIcon(slug: "no-such-platform", name: "Unknown", size: 24)
    }
    .padding()
    .background(Theme.bg)
}
