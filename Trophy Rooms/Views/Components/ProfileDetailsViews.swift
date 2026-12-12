import SwiftUI

/// A round profile picture, falling back to initials on `surface`, like the
/// web's UserAvatar. `framed` is kept so callers compile, and is ignored.
struct ProfileAvatar: View {
    let url: String?
    let name: String?
    let userId: String
    var size: CGFloat = 80
    var framed = false

    var body: some View {
        RemoteImage(url: url) {
            Text(initials)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surface)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    /// The web's getInitials: first and last word, else the first two
    /// letters, else the end of the id (ids share a common prefix)
    private var initials: String {
        if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
            let parts = name.split(separator: " ")
            if parts.count >= 2, let first = parts.first, let last = parts.last {
                return "\(first.prefix(1))\(last.prefix(1))".uppercased()
            }
            return String(name.trimmingCharacters(in: .whitespaces).prefix(2)).uppercased()
        }
        return String(userId.suffix(2)).uppercased()
    }
}

/// Bio and social handles under a profile's name
struct ProfileAbout: View {
    let profile: ProfileDetails

    private var hasBio: Bool { !(profile.bio ?? "").isEmpty }

    var body: some View {
        // Nothing at all when empty, so the header's spacing doesn't double
        if hasBio || !profile.socialLinks.isEmpty {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let bio = profile.bio, !bio.isEmpty {
                Text(bio)
                    .font(.body)
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !profile.socialLinks.isEmpty {
                FlowLayout(spacing: 16) {
                    ForEach(profile.sortedSocialLinks) { link in
                        SocialHandle(link: link)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SocialHandle: View {
    let link: SocialLink

    var body: some View {
        let url = link.url.flatMap(URL.init(string:))
        let label = HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(link.label)
                .foregroundStyle(Theme.text3)
            Text(link.handle)
                .foregroundStyle(Theme.text)
                .underline(url != nil, color: Theme.lineStrong)
        }
        .font(.subheadline)

        if let url {
            Link(destination: url) { label }
                .accessibilityLabel("\(link.label): \(link.handle)")
        } else {
            label
                .accessibilityElement(children: .combine)
        }
    }
}

/// The lists a user pinned to their profile, one cover shelf each, with the
/// rank as the caption. Empty lists are left out. The shelves pad themselves
/// to the page gutter, so place this without horizontal padding.
struct ProfileShowcases: View {
    let profile: ProfileDetails

    var body: some View {
        let lists = ShowcaseList.allCases.filter { !profile.games(for: $0).isEmpty }
        if !lists.isEmpty {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(lists) { list in
                    CoverShelf(
                        title: list.title,
                        entries: profile.games(for: list).enumerated().map { index, game in
                            CoverShelf.Entry(id: game.id, title: game.title, coverUrl: game.coverUrl, caption: "#\(index + 1)")
                        }
                    ) { entry in
                        if let game = profile.games(for: list).first(where: { $0.id == entry.id }) {
                            RouteView(.game(slug: game.slug))
                        }
                    }
                }
            }
        }
    }
}
