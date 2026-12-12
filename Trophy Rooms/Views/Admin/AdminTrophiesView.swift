import SwiftUI
import UniformTypeIdentifiers

/// The trophies in one of a game's trophy lists
struct AdminTrophiesView: View {
    private nonisolated struct Answer: Decodable {
        struct Game: Decodable {
            let id: String
            let title: String
            let achievementSets: [AdminData.TrophyList]?
        }
        let game: Game?
    }

    @State var game: AdminGamePickerSheet.Pick?
    @State var listId: String?
    @State private var lists: [AdminData.TrophyList] = []
    /// The game `lists` belongs to; writes stay off until it matches `game`
    @State private var listsGameId: String?
    @State private var phase = AdminPager<AdminData.Trophy>.Phase.ready
    @State private var editing: Target?
    @State private var deleting: AdminData.Trophy?
    @State private var importing = false
    @State private var error: String?

    private enum Target: Identifiable {
        case new
        case edit(AdminData.Trophy)
        var id: String {
            switch self {
            case .new: "new"
            case .edit(let trophy): trophy.id
            }
        }
    }

    init(game: AdminGamePickerSheet.Pick? = nil, listId: String? = nil) {
        _game = State(initialValue: game)
        _listId = State(initialValue: listId)
    }

    private var list: AdminData.TrophyList? {
        guard listsGameId != nil, listsGameId == game?.id else { return nil }
        return lists.first { $0.id == listId } ?? lists.first
    }

    var body: some View {
        List {
            Group {
                Section {
                    AdminGameField(title: "Game", game: $game)
                    if lists.count > 1 {
                        Picker("Trophy list", selection: Binding(get: { list?.id ?? "" }, set: { listId = $0 })) {
                            ForEach(lists) { Text($0.title).tag($0.id) }
                        }
                    }
                }
                switch phase {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .failed(let message):
                    Text(message).foregroundStyle(Theme.destructive)
                    Button("Try again") { Task { await load() } }
                case .ready:
                    if game == nil {
                        Text("Trophies sit in a game's lists. Pick a game to see them.").foregroundStyle(Theme.text3)
                    } else if lists.isEmpty {
                        Text("This game has no trophy lists yet.").foregroundStyle(Theme.text3)
                    } else if let list {
                        Section {
                            ForEach(list.achievements ?? []) { trophy in
                                Button { editing = .edit(trophy) } label: {
                                    HStack(spacing: 12) {
                                        RemoteImage(url: trophy.iconUrl, icon: "trophy")
                                            .frame(width: 40, height: 40)
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(tint(trophy.tier), lineWidth: 1.5))
                                        AdminRowText(title: trophy.title, detail: trophy.description)
                                    }
                                }
                                .swipeActions {
                                    Button("Delete", role: .destructive) { deleting = trophy }
                                }
                            }
                            if (list.achievements ?? []).isEmpty {
                                Text("No trophies in this list yet.").foregroundStyle(Theme.text3)
                            }
                        } header: {
                            let count = list.achievements?.count ?? 0
                            SectionLabel("\(count) \(count == 1 ? "trophy" : "trophies")")
                        }
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .navigationTitle("Trophies")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Add trophy", systemImage: "plus") { editing = .new }
                    Button("Import from CSV", systemImage: "square.and.arrow.down") { importing = true }
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(list == nil)
                .accessibilityLabel("Add trophies")
            }
        }
        .refreshable { await load() }
        .task(id: game?.id) { await load() }
        .sheet(item: $editing) { target in
            if let list {
                AdminTrophySheet(
                    listId: list.id,
                    trophy: { if case .edit(let trophy) = target { trophy } else { nil } }()
                ) { Task { await load() } }
            }
        }
        .sheet(isPresented: $importing) {
            if let list {
                AdminCSVImportSheet(listId: list.id, existingTitles: (list.achievements ?? []).map(\.title)) { Task { await load() } }
            }
        }
        .confirmationDialog("Delete \(deleting?.title ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete trophy", role: .destructive) {
                guard let trophy = deleting else { return }
                Task {
                    do {
                        try await AdminAPI.write(AdminAPI.deleteAchievement, ["id": trophy.id])
                        await load()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        } message: {
            Text("Every tick of it goes with it.")
        }
        .adminAlert($error)
    }

    private func tint(_ tier: String?) -> Color {
        switch tier {
        case "PLATINUM": Theme.platinum
        case "GOLD": Theme.gold
        case "SILVER": Theme.silver
        default: Theme.bronze
        }
    }

    private func load() async {
        guard let game else {
            lists = []
            listsGameId = nil
            return
        }
        // Another game's lists must not stay on screen (or take writes) while this one loads
        if listsGameId != game.id {
            lists = []
            listsGameId = nil
        }
        if lists.isEmpty { phase = .loading }
        do {
            let answer: Answer = try await AdminAPI.read(AdminAPI.gameTrophies, ["id": game.id])
            guard game.id == self.game?.id else { return }
            lists = answer.game?.achievementSets ?? []
            listsGameId = game.id
            phase = .ready
        } catch is CancellationError {
        } catch {
            guard game.id == self.game?.id else { return }
            phase = .failed(error.localizedDescription)
        }
    }
}

struct AdminTrophySheet: View {
    let listId: String
    let trophy: AdminData.Trophy?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var title: String
    @State private var description: String
    @State private var iconUrl: String
    @State private var tier: String

    init(listId: String, trophy: AdminData.Trophy?, onSaved: @escaping () -> Void) {
        self.listId = listId
        self.trophy = trophy
        self.onSaved = onSaved
        _title = State(initialValue: trophy?.title ?? "")
        _description = State(initialValue: trophy?.description ?? "")
        _iconUrl = State(initialValue: trophy?.iconUrl ?? "")
        _tier = State(initialValue: trophy?.tier ?? "BRONZE")
    }

    var body: some View {
        AdminFormSheet(
            entityName: "trophy",
            isEditing: trophy != nil,
            isSaving: run.busy,
            isValid: !title.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                TextField("Title", text: $title)
                TextField("Description", text: $description, axis: .vertical)
                AdminPicker(title: "Tier", selection: $tier, choices: AdminLabels.tiers)
                TextField("Icon URL", text: $iconUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
        }
    }

    private func save() async {
        var input: [String: Any] = [
            "title": title.trimmingCharacters(in: .whitespaces),
            "description": adminText(description),
            "iconUrl": adminText(iconUrl),
            "tier": tier
        ]
        let saved = await run {
            if let trophy {
                try await AdminAPI.write(AdminAPI.updateAchievement, ["id": trophy.id, "input": input])
            } else {
                input["achievementSetId"] = listId
                try await AdminAPI.write(AdminAPI.createAchievement, ["input": input])
            }
        }
        if saved {
            onSaved()
            dismiss()
        }
    }
}

/// Trophies from a CSV with a title (or name) column and optional description,
/// tier and iconUrl columns. Titles already in the list are skipped, checked here.
struct AdminCSVImportSheet: View {
    let listId: String
    let existingTitles: [String]
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var rows: [[String: String]] = []
    @State private var choosing = false
    @State private var result: String?
    @State private var imported: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        Button(rows.isEmpty ? "Choose a CSV file" : "Choose a different file") { choosing = true }
                    } footer: {
                        Text("Needs a title (or name) column. Optional: description, tier, iconUrl.")
                    }
                    if !rows.isEmpty {
                        Section {
                            ForEach(Array(rows.prefix(10).enumerated()), id: \.offset) { _, row in
                                AdminRowText(title: row["title"] ?? "", detail: row["description"])
                            }
                            if rows.count > 10 {
                                Text("and \(rows.count - 10) more").foregroundStyle(Theme.text3)
                            }
                        } header: {
                            SectionLabel("\(rows.count) \(rows.count == 1 ? "trophy" : "trophies") in the file")
                        }
                        Section {
                            Button(run.busy ? "Importing" : "Import") { Task { await importRows() } }
                                .disabled(run.busy)
                        }
                    }
                    if let result { Section { Text(result).foregroundStyle(Theme.text) } }
                    if let error = run.error { Section { Text(error).foregroundStyle(Theme.destructive) } }
                }
                .themedGroupedRows()
            }
            .themedGroupedList()
            .navigationTitle("Import CSV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .plainText]) { picked in
                read(picked)
            }
        }
    }

    private func read(_ picked: Result<URL, Error>) {
        result = nil
        run.error = nil
        do {
            let url = try picked.get()
            guard url.startAccessingSecurityScopedResource() else { throw AdminAPI.Refused(message: "Couldn't open that file.") }
            defer { url.stopAccessingSecurityScopedResource() }
            rows = try Self.rows(from: String(contentsOf: url, encoding: .utf8))
        } catch {
            rows = []
            run.error = error.localizedDescription
        }
    }

    private func importRows() async {
        // Titles this sheet already created count as in the list, so a retry after a failure goes on from there
        let inList = Set((existingTitles + imported).map { $0.lowercased() })
        var seen = Set<String>()
        var created = 0, already = 0, repeated = 0, untitled = 0
        _ = await run {
            for row in rows {
                guard let title = row["title"], !title.isEmpty else {
                    untitled += 1
                    continue
                }
                if inList.contains(title.lowercased()) {
                    already += 1
                    continue
                }
                guard seen.insert(title.lowercased()).inserted else {
                    repeated += 1
                    continue
                }
                var input: [String: Any] = ["achievementSetId": listId, "title": title]
                if let description = row["description"], !description.isEmpty { input["description"] = description }
                if let iconUrl = row["iconurl"], !iconUrl.isEmpty { input["iconUrl"] = iconUrl }
                if let tier = row["tier"]?.uppercased(), AdminLabels.tiers.contains(where: { $0.value == tier }) { input["tier"] = tier }
                try await AdminAPI.write(AdminAPI.createAchievement, ["input": input])
                imported.append(title)
                created += 1
            }
        }
        let skips = [(already, "already in the list"), (repeated, "repeated in the file"), (untitled, "without a title")]
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)" }
        result = (run.error == nil ? "Created \(created)." : "Stopped after creating \(created).")
            + (skips.isEmpty ? "" : " Skipped \(skips.joined(separator: ", ")).")
        if created > 0 { onDone() }
    }

    /// The file's rows keyed by lowercased header; a name column counts as title, icon and icon_url as iconurl
    static func rows(from content: String) throws -> [[String: String]] {
        let table = try parse(content.replacingOccurrences(of: "\r\n", with: "\n"))
        guard let header = table.first?.map({ $0.lowercased() }) else { return [] }
        let aliases = ["name": "title", "desc": "description", "icon": "iconurl", "icon_url": "iconurl"]
        let keys = header.map { aliases[$0] ?? $0 }
        guard keys.contains("title") else { throw AdminAPI.Refused(message: "The CSV needs a title or name column.") }
        return table.dropFirst().map { cells in
            Dictionary(zip(keys, cells), uniquingKeysWith: { first, _ in first })
        }
    }

    /// RFC 4180: a quote opens a quoted field only at the field's start, and
    /// "" inside it is one literal quote. A quote elsewhere is kept as text.
    /// A file that ends inside quotes is refused, naming the row the quote opened on.
    static func parse(_ content: String) throws -> [[String]] {
        let chars = Array(content)
        var result: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var record = 1
        var openedOn = 1
        func endField() {
            row.append(field.trimmingCharacters(in: .whitespaces))
            field = ""
        }
        func endRow() {
            endField()
            if !row.allSatisfy(\.isEmpty) { result.append(row) }
            row = []
        }
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if quoted {
                if char != "\"" {
                    field.append(char)
                } else if index + 1 < chars.count, chars[index + 1] == "\"" {
                    field.append("\"")
                    index += 1
                } else {
                    quoted = false
                }
            } else if char == "\"", field.allSatisfy(\.isWhitespace) {
                quoted = true
                openedOn = record
                field = ""
            } else if char == "," {
                endField()
            } else if char == "\n" {
                endRow()
                record += 1
            } else if char != "\r" {
                field.append(char)
            }
            index += 1
        }
        if quoted { throw AdminAPI.Refused(message: "Row \(openedOn) has an unclosed quote.") }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return result
    }
}
