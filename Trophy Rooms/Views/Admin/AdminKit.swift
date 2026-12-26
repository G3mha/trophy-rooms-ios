import SwiftUI

typealias AdminChoices = [(value: String, label: String)]

/// How the catalog's enum values read in admin, in the order pickers list them
enum AdminLabels {
    static let gameTypes: AdminChoices = [("BASE_GAME", "Base game"), ("FANGAME", "Fangame"), ("MOD", "Mod"), ("ROM_HACK", "ROM hack")]
    static let dlcTypes: AdminChoices = [("DLC", "DLC"), ("EXPANSION", "Expansion"), ("FREE_UPDATE", "Free update")]
    static let listTypes: AdminChoices = [("OFFICIAL", "Official"), ("COMPLETIONIST", "Completionist"), ("CUSTOM", "Custom")]
    static let platformKinds: AdminChoices = [
        ("CONSOLE", "Console"), ("HANDHELD", "Handheld"), ("HYBRID", "Hybrid"), ("PC", "PC"), ("MOBILE", "Mobile"), ("OTHER", "Other")
    ]
    /// A platform's launch regions are their own short codes, not the Region enum
    static let launchRegions: AdminChoices = [
        ("NA", "North America"), ("EU", "Europe"), ("JP", "Japan"), ("AU", "Australia"), ("WW", "Worldwide"), ("OTHER", "Other region")
    ]
    static let regions: AdminChoices = [
        ("NORTH_AMERICA", "North America"), ("EUROPE", "Europe"), ("JAPAN", "Japan"), ("AUSTRALIA", "Australia"),
        ("ASIA", "Asia"), ("KOREA", "Korea"), ("BRAZIL", "Brazil"), ("WORLDWIDE", "Worldwide"), ("OTHER", "Other region")
    ]
    /// As they read after "This game is"
    static let relationKinds: AdminChoices = [("REMAKE_OF", "a remake of"), ("BASED_ON", "based on")]
    static let playMethods: AdminChoices = [
        ("BACKWARD_COMPATIBLE", "Backward compatible"), ("NATIVE", "Native"), ("OFFICIAL_EMULATION", "Official emulation"),
        ("EMULATOR", "Emulator"), ("FPGA", "FPGA"), ("STREAMING", "Streaming")
    ]
    static let tiers: AdminChoices = [("BRONZE", "Bronze"), ("SILVER", "Silver"), ("GOLD", "Gold"), ("PLATINUM", "Platinum")]
    static let visibilities: AdminChoices = [("PRIVATE", "Private"), ("PUBLIC", "Public")]

    static func label(_ choices: AdminChoices, _ value: String?) -> String {
        guard let value else { return "" }
        return choices.first { $0.value == value }?.label ?? value
    }
}

/// Catalog dates are UTC midnight, so a date field reads and writes the UTC day
enum AdminDate {
    static let utc = TimeZone(identifier: "UTC")!

    static func date(_ iso: String?) -> Date? {
        guard let day = iso?.prefix(10) else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = utc
        return formatter.date(from: String(day))
    }

    static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = utc
        return formatter.string(from: date) + "T00:00:00.000Z"
    }

    static func text(_ iso: String?) -> String {
        guard let date = date(iso) else { return "" }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: utc))
    }
}

/// A write in flight and the message of the one that failed
@Observable
final class AdminRun {
    var busy = false
    var error: String?

    /// True when `work` finished without throwing
    func callAsFunction(_ work: () async throws -> Void) async -> Bool {
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await work()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

/// A list a screen loads, a page at a time ("Load more"). `fetch` answers a
/// page and the cursor of the next one, or nil on the last page.
@Observable
final class AdminPager<Item: Identifiable> {
    typealias Page = (items: [Item], next: String?)

    enum Phase: Equatable {
        case loading, ready, failed(String)
    }

    var items: [Item] = []
    var phase: Phase = .loading
    var hasMore = false
    var loadingMore = false
    var moreError: String?
    private var cursor: String?
    private var fetch: ((String?) async throws -> Page)?
    private var generation = 0

    /// Starts the list over. A newer reload drops an older one still in flight.
    func reload(_ fetch: @escaping (String?) async throws -> Page) async {
        self.fetch = fetch
        generation += 1
        let mine = generation
        // No "Load more" until this lands: it would page the new search from the old cursor
        hasMore = false
        if items.isEmpty { phase = .loading }
        do {
            let page = try await fetch(nil)
            guard mine == generation else { return }
            items = page.items
            cursor = page.next
            hasMore = page.next != nil
            phase = .ready
        } catch is CancellationError {
            // The rows on screen are still the old ones, so their cursor still pages them
            if mine == generation { hasMore = cursor != nil }
        } catch {
            guard mine == generation else { return }
            phase = .failed(error.localizedDescription)
        }
    }

    func reload() async {
        if let fetch { await reload(fetch) }
    }

    func loadMore() async {
        guard let fetch, hasMore, !loadingMore else { return }
        loadingMore = true
        moreError = nil
        let mine = generation
        defer { loadingMore = false }
        do {
            let page = try await fetch(cursor)
            guard mine == generation else { return }
            let known = Set(items.map(\.id))
            items += page.items.filter { !known.contains($0.id) }
            cursor = page.next
            hasMore = page.next != nil
        } catch {
            moreError = error.localizedDescription
        }
    }
}

extension View {
    /// A write the API refused or that failed, said as it came back
    func adminAlert(_ message: Binding<String?>) -> some View {
        alert("Couldn’t do that", isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

/// The footer of a paged admin list
struct AdminLoadMore<Item: Identifiable>: View {
    let pager: AdminPager<Item>

    var body: some View {
        if pager.hasMore {
            VStack(spacing: 8) {
                if let error = pager.moreError {
                    Text(error).font(.footnote).foregroundStyle(Theme.destructive)
                }
                Button {
                    Task { await pager.loadMore() }
                } label: {
                    if pager.loadingMore {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Load more").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.secondary)
                .disabled(pager.loadingMore)
            }
            .listRowBackground(Color.clear)
        }
    }
}

/// The three states of a paged list around its rows
struct AdminPagedList<Item: Identifiable, Row: View>: View {
    let pager: AdminPager<Item>
    let emptyIcon: EmptyStateView.Icon
    let emptyTitle: String
    var emptySubtitle: String?
    let onRetry: () -> Void
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        switch pager.phase {
        case .loading:
            CabinetLoadingView("Loading")
        case .failed(let message):
            ErrorStateView(message, retryAction: onRetry)
        case .ready:
            if pager.items.isEmpty {
                EmptyStateView(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle)
            } else {
                List {
                    Group {
                        Section {
                            ForEach(pager.items) { row($0) }
                        }
                        // Its own section, so the last row's separator doesn't sit on the button's border
                        if pager.hasMore {
                            Section { AdminLoadMore(pager: pager) }
                        }
                    }
                    .themedGroupedRows()
                }
                .themedGroupedList()
            }
        }
    }
}

/// Title over a gray line of facts: the shape of nearly every admin row
struct AdminRowText: View {
    let title: String
    var detail: String?
    var facts: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(Theme.text)
            if let detail, !detail.isEmpty {
                Text(detail).font(.footnote).foregroundStyle(Theme.text2)
            }
            Facts(facts: facts).font(.footnote).foregroundStyle(Theme.text2)
        }
    }
}

/// A form's choice among catalog enum values
struct AdminPicker: View {
    let title: String
    @Binding var selection: String
    let choices: AdminChoices

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(choices, id: \.value) { Text($0.label).tag($0.value) }
        }
    }
}

/// A form's optional date, UTC days as the catalog keeps them
struct AdminDateField: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        Toggle(title, isOn: Binding(get: { date != nil }, set: { date = $0 ? (date ?? .now) : nil }))
        if let current = date {
            DatePicker("Date", selection: Binding(get: { current }, set: { date = $0 }), displayedComponents: .date)
                .environment(\.timeZone, AdminDate.utc)
        }
    }
}

/// Picks a game by title: the admin forms that name one
struct AdminGamePickerSheet: View {
    struct Pick: Identifiable, Hashable {
        let id: String
        let title: String
    }

    private struct Found: Decodable {
        let games: AdminAPI.Connection<AdminData.GameRow>?
    }

    let onPick: (Pick) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var results: [AdminData.GameRow] = []
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if let error {
                        Text(error).foregroundStyle(Theme.destructive)
                    }
                    ForEach(results) { game in
                        Button {
                            onPick(Pick(id: game.id, title: game.title ?? ""))
                            dismiss()
                        } label: {
                            AdminRowText(
                                title: game.title ?? "",
                                detail: (game.releases ?? []).compactMap { $0.platform?.name }.joined(separator: ", ")
                            )
                        }
                    }
                }
                .themedGroupedRows()
            }
            .themedGroupedList()
            .overlay {
                if results.isEmpty && error == nil {
                    EmptyStateView(icon: .search, title: search.isEmpty ? "Search for a game" : "No games match")
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Game title")
            .textInputAutocapitalization(.never)
            .screenTitle("Pick a game")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task(id: search) {
                let term = search.trimmingCharacters(in: .whitespaces)
                guard !term.isEmpty else {
                    results = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                do {
                    let found: Found = try await AdminAPI.read(AdminAPI.gameSearch, ["search": term])
                    results = found.games?.nodes ?? []
                    error = nil
                } catch is CancellationError {
                    return
                } catch {
                    self.error = error.localizedDescription
                }
            }
        }
    }
}

/// A game field that opens the picker
struct AdminGameField: View {
    let title: String
    @Binding var game: AdminGamePickerSheet.Pick?
    @State private var picking = false

    var body: some View {
        Button { picking = true } label: {
            HStack {
                Text(title).foregroundStyle(Theme.text)
                Spacer()
                Text(game?.title ?? "Pick a game").foregroundStyle(Theme.text2)
            }
        }
        .sheet(isPresented: $picking) { AdminGamePickerSheet { game = $0 } }
    }
}

/// The releases a trophy list or a DLC links, by edition: one toggle per release
struct AdminReleaseChecklist: View {
    let editions: [AdminData.Edition]
    @Binding var selected: Set<String>

    var body: some View {
        ForEach(editions) { edition in
            Section {
                ForEach(edition.releases ?? []) { release in
                    Toggle(release.platform?.name ?? "Release", isOn: Binding(
                        get: { selected.contains(release.id) },
                        set: { if $0 { selected.insert(release.id) } else { selected.remove(release.id) } }
                    ))
                }
            } header: {
                SectionLabel(edition.name)
            }
        }
    }
}

/// A form's text with the empty string sent as "no value"
func adminText(_ value: String) -> Any {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? NSNull() : trimmed
}
