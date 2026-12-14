import SwiftUI

/// Trophy lists, A to Z a page at a time: all of them, one game's, or by title.
/// Trusted users and admins see private ones too.
struct AdminListsView: View {
    private nonisolated struct Answer: Decodable { let achievementSets: [AdminData.TrophyList]? }
    private static let pageSize = 50

    @State var game: AdminGamePickerSheet.Pick?
    @State private var pager = AdminPager<AdminData.TrophyList>()
    @State private var search = ""
    @State private var editing: Target?
    @State private var deleting: AdminData.TrophyList?
    @State private var error: String?
    @State private var filtering = false

    private enum Target: Identifiable {
        case new
        case edit(AdminData.TrophyList)
        var id: String {
            switch self {
            case .new: "new"
            case .edit(let list): list.id
            }
        }
    }

    init(game: AdminGamePickerSheet.Pick? = nil) {
        _game = State(initialValue: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { filtering = true } label: {
                    Label(game?.title ?? "All games", systemImage: "gamecontroller")
                        .foregroundStyle(Theme.text)
                }
                Spacer()
                if game != nil {
                    Button("Clear") { game = nil }
                        .buttonStyle(.ghost)
                }
            }
            .padding(.horizontal)
            .frame(minHeight: 44)

            AdminPagedList(
                pager: pager,
                emptyIcon: .trophy,
                emptyTitle: search.isEmpty && game == nil ? "No trophy lists yet" : "No lists match",
                onRetry: { Task { await load() } }
            ) { list in
                NavigationLink {
                    AdminTrophiesView(game: list.game.map { .init(id: $0.id, title: $0.label) }, listId: list.id)
                } label: {
                    AdminRowText(title: list.title, detail: detail(list))
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { deleting = list }
                    Button("Edit") { editing = .edit(list) }.tint(Theme.text3)
                }
            }
        }
        .background(Theme.bg)
        .searchable(text: $search, prompt: "Search by title")
        .navigationTitle("Trophy lists")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add list", systemImage: "plus") { editing = .new }
            }
        }
        .refreshable { await load() }
        .task(id: "\(search)|\(game?.id ?? "")") {
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
        .sheet(isPresented: $filtering) { AdminGamePickerSheet { game = $0 } }
        .sheet(item: $editing) { target in
            AdminListSheet(
                list: { if case .edit(let list) = target { list } else { nil } }(),
                game: game
            ) { Task { await load() } }
        }
        .confirmationDialog("Delete \(deleting?.title ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete list", role: .destructive) {
                guard let list = deleting else { return }
                Task {
                    do {
                        try await AdminAPI.write(AdminAPI.deleteAchievementSet, ["id": list.id])
                        await load()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        } message: {
            Text("Its trophies and every tick of them go with it, and trophies on its releases are settled again.")
        }
        .adminAlert($error)
    }

    private func detail(_ list: AdminData.TrophyList) -> String {
        let count = list.achievementCount ?? 0
        return [
            list.game?.label ?? "",
            list.dlc?.label ?? "",
            AdminLabels.label(AdminLabels.listTypes, list.type),
            list.visibility == "PRIVATE" ? "Private" : "",
            "\(count) \(count == 1 ? "trophy" : "trophies")"
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func load() async {
        let term = search.trimmingCharacters(in: .whitespaces)
        let gameId = game?.id
        await pager.reload { after in
            var variables: [String: Any] = [:]
            if !term.isEmpty { variables["search"] = term }
            if let gameId { variables["gameId"] = gameId }
            if let after { variables["after"] = after }
            let answer: Answer = try await AdminAPI.read(AdminAPI.lists, variables)
            let lists = answer.achievementSets ?? []
            // A full page means there may be more; the cursor is the last id
            return (lists, lists.count == Self.pageSize ? lists.last?.id : nil)
        }
    }
}

/// A trophy list's title, type and the releases it covers. Its DLC is set when it is made.
struct AdminListSheet: View {
    private nonisolated struct Answer: Decodable { let game: AdminData.Game? }

    let list: AdminData.TrophyList?
    let onSaved: () -> Void

    @EnvironmentObject private var adminViewModel: AdminViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var game: AdminGamePickerSheet.Pick?
    @State private var parts: AdminData.Game?
    @State private var title: String
    @State private var type: String
    @State private var visibility: String
    @State private var releaseIds: Set<String>
    @State private var dlcId = ""

    init(list: AdminData.TrophyList?, game: AdminGamePickerSheet.Pick?, onSaved: @escaping () -> Void) {
        self.list = list
        self.onSaved = onSaved
        _game = State(initialValue: list?.game.map { .init(id: $0.id, title: $0.label) } ?? game)
        _title = State(initialValue: list?.title ?? "")
        _type = State(initialValue: list?.type ?? "OFFICIAL")
        _visibility = State(initialValue: list?.visibility ?? "PRIVATE")
        _releaseIds = State(initialValue: Set((list?.releases ?? []).map(\.id)))
    }

    var body: some View {
        let privateList = list?.visibility == "PRIVATE"
        AdminFormSheet(
            entityName: "trophy list",
            isEditing: list != nil,
            isSaving: run.busy,
            isValid: game != nil && !title.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                if list == nil {
                    AdminGameField(title: "Game", game: $game)
                }
                TextField("Title", text: $title)
                // Only admins can change a list's type once it's made, and not a private one's
                if list == nil || (adminViewModel.isAdmin && !privateList) {
                    AdminPicker(title: "Type", selection: $type, choices: AdminLabels.listTypes)
                }
                if type == "CUSTOM" {
                    AdminPicker(title: "Visibility", selection: $visibility, choices: AdminLabels.visibilities)
                }
            } footer: {
                if privateList {
                    Text("A private list’s type can’t change until its owner publishes it.")
                }
            }
            if game != nil {
                if let parts {
                    AdminReleaseChecklist(editions: parts.editions ?? [], selected: $releaseIds)
                    if list == nil && !(parts.dlcs ?? []).isEmpty {
                        Section {
                            Picker("DLC", selection: $dlcId) {
                                Text("None, the base game’s list").tag("")
                                ForEach(parts.dlcs ?? []) { Text($0.name).tag($0.id) }
                            }
                        }
                    }
                } else {
                    Section { ProgressView() }
                }
            }
        }
        .task(id: game?.id) {
            guard let game else { return }
            parts = nil
            do {
                let answer: Answer = try await AdminAPI.read(AdminAPI.game, ["id": game.id])
                parts = answer.game
            } catch {
                run.error = error.localizedDescription
            }
        }
        .onChange(of: game?.id) { _, _ in
            if list == nil {
                releaseIds = []
                dlcId = ""
            }
        }
    }

    private func save() async {
        let name = title.trimmingCharacters(in: .whitespaces)
        let saved = await run {
            if let list {
                // Each field goes only when it changed: a type change is for admins, and new releases settle trophies
                var input: [String: Any] = ["title": name]
                if type != list.type { input["type"] = type }
                if type == "CUSTOM" && visibility != list.visibility { input["visibility"] = visibility }
                if releaseIds != Set((list.releases ?? []).map(\.id)) { input["releaseIds"] = Array(releaseIds) }
                try await AdminAPI.write(AdminAPI.updateAchievementSet, ["id": list.id, "input": input])
            } else if let game {
                var input: [String: Any] = ["gameId": game.id, "title": name, "type": type, "releaseIds": Array(releaseIds)]
                if type == "CUSTOM" { input["visibility"] = visibility }
                if !dlcId.isEmpty { input["dlcId"] = dlcId }
                try await AdminAPI.write(AdminAPI.createAchievementSet, ["input": input])
            }
        }
        if saved {
            onSaved()
            dismiss()
        }
    }
}
