import SharedAccount
import SwiftUI

/// One game's DLC. "Sold for" is the releases a DLC is linked to directly.
struct AdminDLCsView: View {
    private nonisolated struct Answer: Decodable { let game: AdminData.Game? }

    @EnvironmentObject private var adminViewModel: AdminViewModel
    @State var game: AdminGamePickerSheet.Pick?
    @State private var data: AdminData.Game?
    @State private var phase = AdminPager<AdminData.Game>.Phase.ready
    @State private var editing: Target?
    @State private var deleting: AdminData.DLC?
    @State private var error: String?

    private enum Target: Identifiable {
        case new
        case edit(AdminData.DLC)
        var id: String {
            switch self {
            case .new: "new"
            case .edit(let dlc): dlc.id
            }
        }
    }

    init(game: AdminGamePickerSheet.Pick? = nil) {
        _game = State(initialValue: game)
    }

    var body: some View {
        List {
            Group {
                Section { AdminGameField(title: "Game", game: $game) }
                if game != nil {
                    switch phase {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity)
                    case .failed(let message):
                        Text(message).foregroundStyle(Theme.text3)
                        Button("Try again") { Task { await load() } }
                    case .ready:
                        Section {
                            ForEach(data?.dlcs ?? []) { dlc in
                                Button { editing = .edit(dlc) } label: {
                                    HStack(spacing: 12) {
                                        RemoteImage(url: dlc.coverUrl, icon: "puzzlepiece.extension")
                                            .frame(width: 40, height: 40)
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                        AdminRowText(title: dlc.name, detail: AdminLabels.label(AdminLabels.dlcTypes, dlc.type))
                                    }
                                }
                                .swipeActions {
                                    // ADMIN-only on the API
                                    if adminViewModel.isAdmin {
                                        Button("Delete", role: .destructive) { deleting = dlc }
                                    }
                                }
                            }
                            if (data?.dlcs ?? []).isEmpty {
                                Text("No DLC yet.").foregroundStyle(Theme.text3)
                            }
                        }
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .navigationTitle("DLC")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add DLC", systemImage: "plus") { editing = .new }
                    .disabled(data == nil || data?.id != game?.id)
            }
        }
        .task(id: game?.id) { await load() }
        .sheet(item: $editing) { target in
            if let data {
                AdminDLCSheet(game: data, dlc: { if case .edit(let dlc) = target { dlc } else { nil } }()) { Task { await load() } }
            }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete DLC", role: .destructive) {
                guard let dlc = deleting else { return }
                error = nil
                Task {
                    do {
                        try await AdminAPI.write(AdminAPI.deleteDlc, ["id": dlc.id])
                        await load()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        } message: {
            Text("Its trophy lists go with it. The API refuses while players have trophies on it.")
        }
        .errorToast($error)
    }

    private func load() async {
        guard let game else {
            data = nil
            return
        }
        // Another game's DLC must not stay on screen (or take writes) while this one loads
        if data?.id != game.id { data = nil }
        phase = .loading
        do {
            let answer: Answer = try await AdminAPI.read(AdminAPI.game, ["id": game.id])
            guard game.id == self.game?.id else { return }
            data = answer.game
            phase = .ready
        } catch is CancellationError {
        } catch {
            guard game.id == self.game?.id else { return }
            phase = .failed(error.localizedDescription)
        }
    }
}

struct AdminDLCSheet: View {
    let game: AdminData.Game
    let dlc: AdminData.DLC?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var run = AdminRun()
    @State private var name: String
    @State private var slug = ""
    @State private var type: String
    @State private var description: String
    @State private var coverUrl: String
    @State private var soldFor: Set<String>

    init(game: AdminData.Game, dlc: AdminData.DLC?, onSaved: @escaping () -> Void) {
        self.game = game
        self.dlc = dlc
        self.onSaved = onSaved
        _name = State(initialValue: dlc?.name ?? "")
        _type = State(initialValue: dlc?.type ?? "DLC")
        _description = State(initialValue: dlc?.description ?? "")
        _coverUrl = State(initialValue: dlc?.coverUrl ?? "")
        _soldFor = State(initialValue: Set((dlc?.soldForReleases ?? []).map(\.id)))
    }

    var body: some View {
        AdminFormSheet(
            entityName: "DLC",
            isEditing: dlc != nil,
            isSaving: run.busy,
            isValid: !name.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: run.error,
            onCancel: { dismiss() },
            onSave: { Task { await save() } }
        ) {
            Section {
                TextField("Name", text: $name)
                if dlc == nil {
                    TextField("Slug (made from the name when empty)", text: $slug)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                AdminPicker(title: "Type", selection: $type, choices: AdminLabels.dlcTypes)
                TextField("Description", text: $description, axis: .vertical)
                TextField("Cover URL", text: $coverUrl)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            Section {
            } footer: {
                Text("Sold for: the releases it is sold on its own for. Editions and trophy lists that include it reach it too.")
            }
            AdminReleaseChecklist(editions: game.editions ?? [], selected: $soldFor)
        }
    }

    private func save() async {
        var input: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces),
            "type": type,
            "description": adminText(description),
            "coverUrl": adminText(coverUrl),
            "releaseIds": Array(soldFor)
        ]
        let saved = await run {
            if let dlc {
                try await AdminAPI.write(AdminAPI.updateDlc, ["id": dlc.id, "input": input])
            } else {
                input["gameId"] = game.id
                let trimmed = slug.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { input["slug"] = trimmed }
                try await AdminAPI.write(AdminAPI.createDlc, ["input": input])
            }
        }
        if saved {
            onSaved()
            dismiss()
        }
    }
}
