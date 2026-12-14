import SwiftUI

/// Every game, A to Z or by relevance to a search, a page at a time
struct AdminGamesView: View {
    private nonisolated struct Answer: Decodable { let games: AdminAPI.Connection<AdminData.GameRow>? }

    @State private var pager = AdminPager<AdminData.GameRow>()
    @State private var search = ""
    @State private var adding = false

    var body: some View {
        AdminPagedList(
            pager: pager,
            emptyIcon: .layers,
            emptyTitle: search.isEmpty ? "No games yet" : "No games found",
            emptySubtitle: search.isEmpty ? nil : "No games match “\(search)”.",
            onRetry: { Task { await load() } }
        ) { game in
            NavigationLink {
                AdminGameView(id: game.id) { Task { await load() } }
            } label: {
                HStack(spacing: 12) {
                    GameCoverCell(coverUrl: game.coverUrl, title: game.title ?? "")
                        .frame(width: 40)
                        .accessibilityHidden(true)
                    AdminRowText(
                        title: game.title ?? "",
                        detail: ([game.type == "BASE_GAME" ? "" : AdminLabels.label(AdminLabels.gameTypes, game.type)]
                            + [(game.releases ?? []).compactMap { $0.platform?.name }.joined(separator: ", ")])
                            .filter { !$0.isEmpty }.joined(separator: " · ")
                    )
                }
            }
        }
        .background(Theme.bg)
        .searchable(text: $search, prompt: "Search games")
        .navigationTitle("Games")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add game", systemImage: "plus") { adding = true }
            }
        }
        .refreshable { await load() }
        .task(id: search) {
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
        .sheet(isPresented: $adding) {
            AdminGameSheet(game: nil) { Task { await load() } }
        }
    }

    private func load() async {
        let term = search.trimmingCharacters(in: .whitespaces)
        await pager.reload { after in
            var variables: [String: Any] = [:]
            if !term.isEmpty { variables["search"] = term } else { variables["orderBy"] = "TITLE_ASC" }
            if let after { variables["after"] = after }
            let answer: Answer = try await AdminAPI.read(AdminAPI.games, variables)
            let page = answer.games
            return (page?.nodes ?? [], page?.pageInfo.hasNextPage == true ? page?.pageInfo.endCursor : nil)
        }
    }
}

/// One game as admin edits it: details, editions with their releases and
/// dates, and its relations. DLC and trophy lists have their own screens.
struct AdminGameView: View {
    private nonisolated struct Answer: Decodable { let game: AdminData.Game? }

    let id: String
    var onChanged: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var adminViewModel: AdminViewModel
    @State private var game: AdminData.Game?
    @State private var phase = AdminPager<AdminData.Game>.Phase.loading
    @State private var sheet: Sheet?
    @State private var removal: Removal?
    @State private var error: String?

    private enum Sheet: Identifiable {
        case details, newEdition, edition(AdminData.Edition), releases(AdminData.Edition), release(AdminData.Release), relation
        var id: String {
            switch self {
            case .details: "details"
            case .newEdition: "new-edition"
            case .edition(let edition): "edition-\(edition.id)"
            case .releases(let edition): "releases-\(edition.id)"
            case .release(let release): "release-\(release.id)"
            case .relation: "relation"
            }
        }
    }

    private struct Removal: Identifiable {
        enum Kind { case game, edition, release }
        let kind: Kind
        let id: String
        let name: String
    }

    var body: some View {
        Group {
            switch phase {
            case .loading: CabinetLoadingView("Loading game")
            case .failed(let message): ErrorStateView(message) { Task { await load() } }
            case .ready:
                if let game { content(game) } else {
                    EmptyStateView(icon: .gamepad, title: "Game not found", subtitle: "It may have been deleted.")
                }
            }
        }
        .background(Theme.bg)
        .navigationTitle(game?.title ?? "Game")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $sheet) { sheet in
            if let game {
                switch sheet {
                case .details: AdminGameSheet(game: game) { Task { await load(); onChanged() } }
                case .newEdition: AdminEditionSheet(game: game, edition: nil) { Task { await load() } }
                case .edition(let edition): AdminEditionSheet(game: game, edition: edition) { Task { await load() } }
                case .releases(let edition): AdminAddReleasesSheet(edition: edition) { Task { await load() } }
                case .release(let release): AdminReleaseSheet(release: release) { Task { await load() } }
                case .relation: AdminRelationSheet(game: game) { Task { await load() } }
                }
            }
        }
        .confirmationDialog(
            "Delete \(removal?.name ?? "")?",
            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
            titleVisibility: .visible,
            presenting: removal
        ) { removal in
            Button("Delete \(removal.kind == .game ? "game" : removal.kind == .edition ? "edition" : "release")", role: .destructive) {
                Task { await remove(removal) }
            }
        } message: { removal in
            Text(consequence(of: removal.kind))
        }
        .adminAlert($error)
    }

    private func consequence(of kind: Removal.Kind) -> String {
        switch kind {
        case .game: "Its editions, releases, DLC, trophy lists and relations go with it. The API refuses while players have runs, copies, trophies or other data on it."
        case .edition: "Its releases go with it. The API refuses while players have runs, copies or trophies on them."
        case .release: "Its release dates go with it, and products, trophy lists and DLC no longer link it. The API refuses while players have runs, copies or trophies on it."
        }
    }

    private func content(_ game: AdminData.Game) -> some View {
        List {
            Group {
                Section {
                    Button("Edit details") { sheet = .details }
                    if let slug = game.slug {
                        NavigationLink(value: Route.game(slug: slug)) { Text("Game page") }
                    }
                    NavigationLink("DLC") { AdminDLCsView(game: .init(id: game.id, title: game.title)) }
                    NavigationLink("Trophy lists") { AdminListsView(game: .init(id: game.id, title: game.title)) }
                }

                Section {
                    ForEach(game.editions ?? []) { edition in
                        editionRows(edition)
                    }
                    Button("Add edition") { sheet = .newEdition }
                } header: {
                    SectionLabel("Editions")
                }

                Section {
                    ForEach(game.relations ?? []) { relation in
                        Text("\(relation.fromGame?.label ?? "") is \(AdminLabels.label(AdminLabels.relationKinds, relation.kind)) \(relation.toGame?.label ?? "")")
                            .foregroundStyle(Theme.text)
                    }
                    Button("Add relation") { sheet = .relation }
                } header: {
                    SectionLabel("Related games")
                }

                // Deletes are ADMIN-only on the API
                if adminViewModel.isAdmin {
                    Section {
                        Button("Delete game", role: .destructive) { removal = Removal(kind: .game, id: game.id, name: game.title) }
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .refreshable { await load() }
    }

    @ViewBuilder
    private func editionRows(_ edition: AdminData.Edition) -> some View {
        HStack {
            AdminRowText(title: edition.name, detail: edition.isDefault == true ? "Default" : nil)
            Spacer()
            Menu {
                Button("Edit edition") { sheet = .edition(edition) }
                Button("Add releases") { sheet = .releases(edition) }
                if edition.isDefault != true, adminViewModel.isAdmin {
                    Button("Delete edition", role: .destructive) { removal = Removal(kind: .edition, id: edition.id, name: edition.name) }
                }
            } label: {
                Image(systemName: "ellipsis.circle").foregroundStyle(Theme.text2)
            }
            .accessibilityLabel("\(edition.name) actions")
        }
        ForEach(edition.releases ?? []) { release in
            Button { sheet = .release(release) } label: {
                AdminRowText(
                    title: release.platform?.name ?? "Release",
                    detail: (release.releaseDates ?? []).map {
                        "\(AdminLabels.label(AdminLabels.regions, $0.region)) \(AdminDate.text($0.date))"
                    }.joined(separator: " · ")
                )
            }
            .padding(.leading, 16)
            .swipeActions {
                if adminViewModel.isAdmin {
                    Button("Delete", role: .destructive) {
                        removal = Removal(kind: .release, id: release.id, name: "\(edition.name) on \(release.platform?.name ?? "this platform")")
                    }
                }
            }
        }
        if (edition.releases ?? []).isEmpty {
            Text("No releases yet.").font(.footnote).foregroundStyle(Theme.text3).padding(.leading, 16)
        }
    }

    private func load() async {
        do {
            let answer: Answer = try await AdminAPI.read(AdminAPI.game, ["id": id])
            game = answer.game
            phase = .ready
        } catch is CancellationError {
        } catch {
            if game == nil { phase = .failed(error.localizedDescription) } else { self.error = error.localizedDescription }
        }
    }

    private func remove(_ removal: Removal) async {
        do {
            switch removal.kind {
            case .game: try await AdminAPI.write(AdminAPI.deleteGame, ["id": removal.id])
            case .edition: try await AdminAPI.write(AdminAPI.deleteEdition, ["id": removal.id])
            case .release: try await AdminAPI.write(AdminAPI.deleteRelease, ["id": removal.id])
            }
            if removal.kind == .game {
                onChanged()
                dismiss()
            } else {
                await load()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// A game's own fields. A new game gets its default edition from the API.
struct AdminGameSheet: View {
    let game: AdminData.Game?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var title: String
    @State private var slug = ""
    @State private var type: String
    @State private var description: String
    @State private var coverUrl: String
    @State private var developer: String
    @State private var publisher: String
    @State private var genre: String
    @State private var firstRelease: Date?

    init(game: AdminData.Game?, onSaved: @escaping () -> Void) {
        self.game = game
        self.onSaved = onSaved
        _title = State(initialValue: game?.title ?? "")
        _type = State(initialValue: game?.type ?? "BASE_GAME")
        _description = State(initialValue: game?.description ?? "")
        _coverUrl = State(initialValue: game?.coverUrl ?? "")
        _developer = State(initialValue: game?.developer ?? "")
        _publisher = State(initialValue: game?.publisher ?? "")
        _genre = State(initialValue: game?.genre ?? "")
        _firstRelease = State(initialValue: AdminDate.date(game?.firstReleaseDate))
    }

    var body: some View {
        AdminFormSheet(
            entityName: "game",
            isEditing: game != nil,
            isSaving: run.busy,
            isValid: !title.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                TextField("Title", text: $title)
                if game == nil {
                    TextField("Slug (made from the title when empty)", text: $slug)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                AdminPicker(title: "Type", selection: $type, choices: AdminLabels.gameTypes)
                TextField("Description", text: $description, axis: .vertical)
                TextField("Cover URL", text: $coverUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            Section {
                TextField("Developer", text: $developer)
                TextField("Publisher", text: $publisher)
                TextField("Genre", text: $genre)
                AdminDateField(title: "First release date", date: $firstRelease)
            }
        }
    }

    private func save() async {
        var input: [String: Any] = [
            "title": title.trimmingCharacters(in: .whitespaces),
            "type": type,
            "description": adminText(description),
            "coverUrl": adminText(coverUrl),
            "developer": adminText(developer),
            "publisher": adminText(publisher),
            "genre": adminText(genre),
            "firstReleaseDate": firstRelease.map { AdminDate.iso($0) } ?? NSNull()
        ]
        let saved = await run {
            if let game {
                try await AdminAPI.write(AdminAPI.updateGame, ["id": game.id, "input": input])
            } else {
                let trimmed = slug.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { input["slug"] = trimmed }
                try await AdminAPI.write(AdminAPI.createGame, ["input": input])
            }
        }
        if saved {
            onSaved()
            dismiss()
        }
    }
}

struct AdminEditionSheet: View {
    let game: AdminData.Game
    let edition: AdminData.Edition?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var name: String
    @State private var slug = ""
    @State private var description: String
    @State private var isDefault: Bool
    @State private var dlcIds: Set<String>

    init(game: AdminData.Game, edition: AdminData.Edition?, onSaved: @escaping () -> Void) {
        self.game = game
        self.edition = edition
        self.onSaved = onSaved
        _name = State(initialValue: edition?.name ?? "")
        _description = State(initialValue: edition?.description ?? "")
        _isDefault = State(initialValue: edition?.isDefault ?? false)
        _dlcIds = State(initialValue: Set((edition?.includedDlcs ?? []).map(\.id)))
    }

    var body: some View {
        AdminFormSheet(
            entityName: "edition",
            isEditing: edition != nil,
            isSaving: run.busy,
            isValid: !name.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                TextField("Name", text: $name)
                if edition == nil {
                    TextField("Slug (made from the name when empty)", text: $slug)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                TextField("Description", text: $description, axis: .vertical)
                // A game always has one default, so the default changes by picking another
                if edition?.isDefault != true {
                    Toggle("Make it the default edition", isOn: $isDefault)
                }
            }
            if !(game.dlcs ?? []).isEmpty {
                Section {
                    ForEach(game.dlcs ?? []) { dlc in
                        Toggle(dlc.name, isOn: Binding(
                            get: { dlcIds.contains(dlc.id) },
                            set: { if $0 { dlcIds.insert(dlc.id) } else { dlcIds.remove(dlc.id) } }
                        ))
                    }
                } header: {
                    SectionLabel("Included DLC")
                }
            }
        }
    }

    private func save() async {
        var input: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces),
            "description": adminText(description),
            "isDefault": isDefault,
            "includedDlcIds": Array(dlcIds)
        ]
        let saved = await run {
            if let edition {
                try await AdminAPI.write(AdminAPI.updateEdition, ["id": edition.id, "input": input])
            } else {
                input["gameId"] = game.id
                let trimmed = slug.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { input["slug"] = trimmed }
                try await AdminAPI.write(AdminAPI.createEdition, ["input": input])
            }
        }
        if saved {
            onSaved()
            dismiss()
        }
    }
}

/// Releases of an edition on more platforms; an edition has one per platform
struct AdminAddReleasesSheet: View {
    private nonisolated struct Answer: Decodable { let platforms: [AdminData.Platform]? }

    let edition: AdminData.Edition
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var platforms: [AdminData.Platform]?
    @State private var picked: Set<String> = []

    var body: some View {
        let taken = Set((edition.releases ?? []).compactMap { $0.platform?.id })
        AdminFormSheet(
            title: "Add releases of \(edition.name)",
            isEditing: true,
            isSaving: run.busy,
            isValid: !picked.isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                if let platforms {
                    ForEach(platforms.filter { $0.hasReleases == true && !taken.contains($0.id) }) { platform in
                        Toggle(platform.name, isOn: Binding(
                            get: { picked.contains(platform.id) },
                            set: { if $0 { picked.insert(platform.id) } else { picked.remove(platform.id) } }
                        ))
                    }
                } else {
                    ProgressView()
                }
            } header: {
                SectionLabel("Platforms")
            }
        }
        .task {
            do {
                let answer: Answer = try await AdminAPI.read(AdminAPI.platforms)
                platforms = answer.platforms ?? []
            } catch {
                run.error = error.localizedDescription
            }
        }
    }

    private func save() async {
        // What stays picked is what failed, so trying again doesn't repeat the rest
        let saved = await run {
            for platformId in picked {
                try await AdminAPI.write(AdminAPI.createRelease, ["input": ["editionId": edition.id, "platformId": platformId]])
                picked.remove(platformId)
            }
        }
        onSaved()
        if saved { dismiss() }
    }
}

/// A release's cover, description and dates. A date can be set or moved; the API has no way to remove one.
struct AdminReleaseSheet: View {
    let release: AdminData.Release
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var coverUrl: String
    @State private var description: String
    @State private var dates: [String: Date]

    init(release: AdminData.Release, onSaved: @escaping () -> Void) {
        self.release = release
        self.onSaved = onSaved
        _coverUrl = State(initialValue: release.coverUrl ?? "")
        _description = State(initialValue: release.description ?? "")
        _dates = State(initialValue: Dictionary(
            uniqueKeysWithValues: (release.releaseDates ?? []).compactMap { entry in AdminDate.date(entry.date).map { (entry.region, $0) } }
        ))
    }

    var body: some View {
        let unset = AdminLabels.regions.filter { dates[$0.value] == nil }
        AdminFormSheet(
            title: "\(release.platform?.name ?? "Release") release",
            isEditing: true,
            isSaving: run.busy,
            isValid: true,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                TextField("Cover URL (empty uses the game’s)", text: $coverUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("Description", text: $description, axis: .vertical)
            }
            Section {
                ForEach(AdminLabels.regions.filter { dates[$0.value] != nil }, id: \.value) { region in
                    DatePicker(region.label, selection: Binding(get: { dates[region.value] ?? .now }, set: { dates[region.value] = $0 }), displayedComponents: .date)
                        .environment(\.timeZone, AdminDate.utc)
                }
                if !unset.isEmpty {
                    Menu("Add a region") {
                        ForEach(unset, id: \.value) { region in
                            Button(region.label) { dates[region.value] = .now }
                        }
                    }
                }
            } header: {
                SectionLabel("Release dates")
            }
        }
    }

    private func save() async {
        let cover = coverUrl.trimmingCharacters(in: .whitespaces)
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = await run {
            if cover != (release.coverUrl ?? "") || text != (release.description ?? "") {
                try await AdminAPI.write(AdminAPI.updateRelease, ["id": release.id, "input": ["coverUrl": adminText(cover), "description": adminText(text)]])
            }
            let was = Dictionary(uniqueKeysWithValues: (release.releaseDates ?? []).map { ($0.region, AdminDate.text($0.date)) })
            for (region, date) in dates where was[region] != AdminDate.text(AdminDate.iso(date)) {
                try await AdminAPI.write(AdminAPI.setReleaseDate, ["releaseId": release.id, "region": region, "date": AdminDate.iso(date)])
            }
        }
        onSaved()
        if saved { dismiss() }
    }
}

struct AdminRelationSheet: View {
    let game: AdminData.Game
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var kind = "REMAKE_OF"
    @State private var other: AdminGamePickerSheet.Pick?

    var body: some View {
        AdminFormSheet(
            title: "Relate \(game.title)",
            isEditing: true,
            isSaving: run.busy,
            isValid: other != nil,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                AdminPicker(title: "This game is", selection: $kind, choices: AdminLabels.relationKinds)
                AdminGameField(title: "Game", game: $other)
            }
        }
    }

    private func save() async {
        guard let other else { return }
        let saved = await run {
            try await AdminAPI.write(AdminAPI.relateGames, ["from": game.id, "kind": kind, "to": other.id])
        }
        if saved {
            onSaved()
            dismiss()
        }
    }
}
