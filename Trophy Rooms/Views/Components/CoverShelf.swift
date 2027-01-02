import SwiftUI

/// A section heading over a horizontal row of covers, each linking to
/// `destination`. Renders nothing when `entries` is empty, so no heading
/// shows over an empty row. It pads its own content to the page gutter, so
/// place it without horizontal padding and the row scrolls edge to edge.
// Not generic over the destination, so callers can name `CoverShelf.Entry`
// when they build entries ahead of the call.
struct CoverShelf: View {
    struct Entry: Identifiable {
        let id: String
        let title: String
        let coverUrl: String?
        var caption: String? = nil
    }

    let title: String
    let entries: [Entry]
    let destination: (Entry) -> AnyView

    init<Destination: View>(
        title: String,
        entries: [Entry],
        @ViewBuilder destination: @escaping (Entry) -> Destination
    ) {
        self.title = title
        self.entries = entries
        self.destination = { AnyView(destination($0)) }
    }

    var body: some View {
        if entries.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(Theme.display(22, relativeTo: .title2))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(entries) { entry in
                            NavigationLink {
                                destination(entry)
                            } label: {
                                cell(entry)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
                .fadesBeforeSideBar()
            }
        }
    }

    private func cell(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            GameCoverCell(coverUrl: entry.coverUrl, title: entry.title)
            Text(entry.title)
                .font(.footnote)
                .foregroundStyle(Theme.text)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            if let caption = entry.caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Theme.text3)
            }
        }
        .frame(width: 100)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([entry.title, entry.caption].compactMap { $0 }.joined(separator: ", "))
    }
}

#Preview {
    NavigationStack {
        CoverShelf(
            title: "Favorites",
            entries: [
                .init(id: "1", title: "The Legend of Zelda: Tears of the Kingdom", coverUrl: nil, caption: "#1"),
                .init(id: "2", title: "Metroid Dread", coverUrl: "https://invalid.example/cover.jpg", caption: "#2"),
                .init(id: "3", title: "Super Mario Odyssey", coverUrl: nil, caption: "#3"),
            ]
        ) { entry in
            Text(entry.title)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
    }
}
