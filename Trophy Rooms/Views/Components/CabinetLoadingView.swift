import SwiftUI

/// The app's loading state: a pulsing skeleton shaped like the content on its
/// way, headings included, so nothing moves when it lands. The message is what
/// VoiceOver reads.
///
/// Fills the available space on purpose: a view that sizes to its own content
/// makes any canvas behind it shrink to a small patch and leaves the rest of
/// the screen black.
struct CabinetLoadingView: View {
    enum Layout {
        /// Cover thumbnail and two lines per row: lists, search
        case rows
        /// Filter pills over rows: the library
        case filteredRows
        /// Filter pills over a grid of titled covers: collection, buylist, sell list
        case grid
        /// Totals, then a heading over rows: the Trophy Room
        case totals
        /// Totals, then a day's label over rows: the play journal
        case journal
        /// Cover beside its title, the description, the count and the Platinum, then the trophies
        case game(signedIn: Bool)
        /// Cover beside its title, the description, then the DLC's trophies
        case dlc(signedIn: Bool)
        /// Cover beside its title, then the games it holds
        case product(signedIn: Bool)
        /// Avatar beside the name, totals, then a heading over rows
        case profile
        /// Home's two shelves, while the grid under them has already loaded
        case shelves
        /// The game count over the grid, under the shelves unless a search or filter hides them
        case home(shelves: Bool)
        /// Rank, avatar, name and score per row, under the leaderboard's own filters
        case leaderboard(hasSubtitles: Bool)
        /// Icon, name, date and one line per row, under the activity feed's own filters
        case activity
        /// The trophy count and the Platinum, on a Game page whose lists are still loading
        case platinum
        /// The filter and one row per trophy, on the same page
        case trophies(ticks: Bool)
        /// The count, the filter and one titled list, on a DLC page whose lists are still loading
        case dlcTrophies(ticks: Bool)
    }

    static let fill = Color(.tertiarySystemFill)

    let message: String
    let layout: Layout

    /// These load inside a tab or page that's already padded
    private var isInset: Bool {
        switch layout {
        case .leaderboard, .activity, .platinum, .trophies, .dlcTrophies: false
        default: true
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    init(_ message: String, layout: Layout = .rows) {
        self.message = message
        self.layout = layout
    }

    var body: some View {
        skeleton
            .padding(.horizontal, isInset ? nil : 0)
            // The zero minimums keep a skeleton taller than the screen pinned to the top. Inside a
            // tab or page it keeps its height, so it runs under the tab bar as the real rows do.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: isInset ? 0 : nil, maxHeight: .infinity, alignment: .top)
            .clipped()
            // Only the opacity animates. With `animation(_:value:)` a nav bar settling during a
            // push joined the pulse, and the whole skeleton bobbed up and down.
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                $0.opacity(pulsing ? 0.5 : 1)
            }
            // Under Reduce Motion the pulse never starts, so it rests at full opacity
            .onAppear { pulsing = !reduceMotion }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(message)
    }

    @ViewBuilder
    private var skeleton: some View {
        switch layout {
        case .rows:
            rows.padding(.top, 8)
        case .filteredRows:
            VStack(alignment: .leading, spacing: 0) {
                pills
                rows
            }
        case .grid:
            VStack(alignment: .leading, spacing: 12) {
                pills
                grid { titledCover }
            }
        case .totals:
            VStack(alignment: .leading, spacing: 28) {
                totals(["Platinums", "Trophies", "Games"])
                section("Platinums")
            }
            .padding(.top)
        case .journal:
            // The gaps are what a plain List puts around its sections and rows
            VStack(alignment: .leading, spacing: 49) {
                totals(["Streak", "This week", "All time"])
                VStack(alignment: .leading, spacing: 9) {
                    line("Yesterday", .caption)
                    rows(padding: 18.5) { row(coverWidth: 40) }
                }
            }
            .padding(.top, 8)
        case .game(let signedIn):
            VStack(alignment: .leading, spacing: 24) {
                header(hasPlatforms: true) {
                    FlowLayout(spacing: 10) {
                        releasePicker
                        if signedIn {
                            copyButtons
                        }
                    }
                }
                description
                platinum
                if signedIn {
                    block("Your play") { button("Start a run", "plus") }
                }
                block("Trophies") { trophies(ticks: signedIn) }
            }
            .padding(.top)
        case .dlc(let signedIn):
            VStack(alignment: .leading, spacing: 24) {
                header(hasPlatforms: false) { releasePicker }
                description
                block("Trophies") { dlcTrophies(ticks: signedIn) }
            }
            .padding(.top)
        case .product(let signedIn):
            VStack(alignment: .leading, spacing: 24) {
                header(hasPlatforms: false) {
                    if signedIn {
                        FlowLayout(spacing: 10) { copyButtons }
                    }
                }
                block("Game") { rows(spacing: 12) { row(coverWidth: 48) } }
            }
            .padding(.top)
        case .profile:
            profile.padding(.top)
        case .shelves:
            shelves
        case .home(let showsShelves):
            VStack(alignment: .leading, spacing: 12) {
                if showsShelves {
                    shelves.padding(.top, 8)
                }
                HStack {
                    line("47,000 games", .subheadline)
                    Spacer()
                    line("Filter games", .subheadline)
                }
                // As tall as the Filter button
                .frame(minHeight: 28)
                .padding(.top, 8)
                grid { cover }
            }
        case .leaderboard(let hasSubtitles):
            rows(5) { player(hasSubtitle: hasSubtitles) }
        case .activity:
            rows(10) { event }
        case .platinum:
            platinum
        case .trophies(let ticks):
            trophies(ticks: ticks)
        case .dlcTrophies(let ticks):
            dlcTrophies(ticks: ticks)
        }
    }

    // MARK: - Parts

    private var rows: some View {
        rows { row(coverWidth: 48) }
    }

    private func rows(_ count: Int = 6, padding: CGFloat = 10, spacing: CGFloat = 0, @ViewBuilder of row: () -> some View) -> some View {
        VStack(spacing: spacing) {
            ForEach(0..<count, id: \.self) { [row = row()] index in
                if index > 0 {
                    Hairline()
                }
                row.padding(.vertical, padding)
            }
        }
    }

    private func row(coverWidth: CGFloat) -> some View {
        HStack(spacing: 12) {
            cover(width: coverWidth)
            VStack(alignment: .leading, spacing: 2) {
                line("The name of a longer game", .subheadline)
                line("Earned 14 Dec 2026", .footnote)
            }
            Spacer(minLength: 0)
        }
    }

    private func player(hasSubtitle: Bool) -> some View {
        HStack(spacing: 12) {
            line("1", .subheadline).frame(minWidth: 24, alignment: .leading)
            Circle().fill(Self.fill).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                line("Player name", .subheadline)
                if hasSubtitle {
                    line("The name of a game", .caption)
                }
            }
            Spacer(minLength: 8)
            line("572", .subheadline)
        }
    }

    private var event: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            // The symbol is taller than the name beside it, so it sets the row's height
            Image(systemName: "trophy.fill")
                .font(.subheadline)
                .hidden()
                .overlay { RoundedRectangle(cornerRadius: 4).fill(Self.fill) }
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    line("Player name", .subheadline)
                    Spacer(minLength: 8)
                    line("2 days ago", .caption)
                }
                line("Earned the Platinum in a game", .footnote)
            }
        }
    }

    private func grid(@ViewBuilder of cell: () -> some View) -> some View {
        LazyVGrid(columns: GameCoverGridLayout.columns(), spacing: 12) {
            ForEach(0..<12, id: \.self) { [cell = cell()] _ in cell }
        }
    }

    private var pills: some View {
        HStack(spacing: 18) {
            ForEach(["All 52", "Playing 4", "Finished 12"], id: \.self) { line($0, .subheadline) }
        }
        .frame(minHeight: 44)
    }

    private func totals(_ labels: [String]) -> some View {
        FlowLayout(spacing: 28) {
            ForEach(labels, id: \.self) { label in
                VStack(alignment: .leading, spacing: 2) {
                    line("52", Theme.display(28, relativeTo: .title))
                    line(label, .footnote)
                }
            }
        }
    }

    private func heading(_ sample: String) -> some View {
        line(sample, Theme.display(22, relativeTo: .title2))
    }

    private func section(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            heading(title)
            rows
        }
    }

    private func header(hasPlatforms: Bool, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .bottom, spacing: 16) {
                cover(width: 120)
                VStack(alignment: .leading, spacing: 8) {
                    line("Game title", Theme.display(32, relativeTo: .largeTitle))
                    line("Developer 2026", .subheadline)
                    if hasPlatforms {
                        line("PS4", .footnote)
                    }
                }
            }
            buttons()
        }
    }

    /// A menu like the real one, which doesn't come out the same size as a button
    private var releasePicker: some View {
        Menu("PlayStation 5, Standard") {}
            .lineLimit(1)
            .menuStyle(.button)
            .buttonStyle(.secondary)
            .hidden()
            .overlay { Capsule().fill(Self.fill) }
    }

    @ViewBuilder
    private var copyButtons: some View {
        button("Add to collection", "plus")
        button("Add to buylist", "cart")
    }

    /// Sized by the real button, so a row of them wraps where the real row does
    private func button(_ title: String, _ icon: String) -> some View {
        Button(title, systemImage: icon) {}
            .buttonStyle(.secondary)
            .hidden()
            .overlay { Capsule().fill(Self.fill) }
    }

    /// Three lines and the "See more..." under them
    private var description: some View {
        VStack(alignment: .leading, spacing: 8) {
            // One text: a paragraph's lines sit further apart than three texts do
            Text(" ")
                .font(.body)
                .lineLimit(3, reservesSpace: true)
                .hidden()
                .frame(maxWidth: .infinity)
                .overlay {
                    VStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 4).fill(Self.fill).padding(.vertical, 3)
                        }
                    }
                }
            line("See more...", .subheadline)
        }
    }

    /// A hairline and a small label over a page's section
    private func block(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Hairline()
            line(label, .caption)
            content()
        }
    }

    private var platinum: some View {
        VStack(alignment: .leading, spacing: 24) {
            trophyCount
            block("Platinum") {
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 4).fill(Self.fill).frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        heading("Platinum")
                        line("50 trophies to go", .subheadline)
                    }
                }
            }
        }
    }

    private var trophyCount: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                line("0 / 50", Theme.display(34, relativeTo: .largeTitle))
                line("trophies earned", .subheadline)
            }
            VStack(alignment: .leading, spacing: 8) {
                Rectangle().fill(Self.fill).frame(height: 4)
                line("0 / 5 Gold 0 / 15 Silver", .footnote)
            }
        }
    }

    private func trophies(ticks: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if ticks {
                filterPicker
            }
            trophyRows(ticks: ticks)
        }
    }

    private func dlcTrophies(ticks: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if ticks {
                trophyCount
                filterPicker
            }
            VStack(alignment: .leading, spacing: 4) {
                line("Trophy list", .subheadline)
                trophyRows(ticks: ticks)
            }
            .padding(.top, 8)
        }
    }

    private var filterPicker: some View {
        TrophyFilterPicker(filter: .constant(.all))
            .hidden()
            .overlay { Capsule().fill(Self.fill) }
    }

    private func trophyRows(ticks: Bool) -> some View {
        rows {
            HStack(spacing: 10) {
                if ticks {
                    Circle().fill(Self.fill).frame(width: 24, height: 24).frame(width: 44, height: 44)
                }
                RoundedRectangle(cornerRadius: 4).fill(Self.fill).frame(width: 46, height: 46)
                line("The name of a trophy", .subheadline)
                Spacer(minLength: 0)
                line("eye", .caption)
            }
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    Circle().fill(Self.fill).frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        line("Player", Theme.display(32, relativeTo: .largeTitle))
                        line("Member since May 2026", .footnote)
                    }
                }
                Hairline()
                totals(["Platinums", "Trophies", "Games"])
            }
            section("Playing")
        }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 16) {
                heading("Popular this week")
                HStack(alignment: .top, spacing: 12) {
                    ForEach(0..<6, id: \.self) { _ in
                        titledCover.frame(width: 100)
                    }
                }
                // Runs off the trailing edge, as the shelf does
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 6) {
                heading("Recent Platinums")
                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { _ in
                        row(coverWidth: 36).padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private var cover: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Self.fill)
            .aspectRatio(3 / 4, contentMode: .fit)
    }

    /// A fixed height too, so a skeleton taller than the screen runs off it instead of squashing
    private func cover(width: CGFloat) -> some View {
        cover.frame(width: width, height: width * 4 / 3)
    }

    /// A cover over its title, which keeps room for a second line
    private var titledCover: some View {
        VStack(alignment: .leading, spacing: 6) {
            cover
            Text(" ")
                .font(.footnote)
                .lineLimit(2, reservesSpace: true)
                .hidden()
                .overlay(alignment: .topLeading) { line("Game title", .footnote).fixedSize() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A line of text on its way. Hidden text in the real font sizes it, so it's as tall as the
    /// line that replaces it at every Dynamic Type size.
    private func line(_ sample: String, _ font: Font) -> some View {
        Text(sample)
            .font(font)
            .lineLimit(1)
            .hidden()
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Self.fill)
                    .padding(.vertical, 3)
            }
    }
}

#Preview("Rows") {
    CabinetLoadingView("Searching")
        .background(Theme.bg)
}

#Preview("Leaderboard") {
    CabinetLoadingView("Loading leaderboard...", layout: .leaderboard(hasSubtitles: true))
        .background(Theme.bg)
}

#Preview("Activity") {
    CabinetLoadingView("Loading activity...", layout: .activity)
        .background(Theme.bg)
}

#Preview("Trophy Room") {
    CabinetLoadingView("Loading your trophies", layout: .totals)
        .background(Theme.bg)
}

#Preview("Home") {
    CabinetLoadingView("Loading games...", layout: .home(shelves: true))
        .background(Theme.bg)
}

#Preview("Game") {
    CabinetLoadingView("Loading game", layout: .game(signedIn: true))
        .background(Theme.bg)
}

#Preview("DLC") {
    CabinetLoadingView("Loading DLC", layout: .dlc(signedIn: true))
        .background(Theme.bg)
}

#Preview("Profile") {
    CabinetLoadingView("Loading profile...", layout: .profile)
        .background(Theme.bg)
}
