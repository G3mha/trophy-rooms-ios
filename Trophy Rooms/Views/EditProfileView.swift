import SwiftUI
import PhotosUI

/// Picture, name, bio, social handles and pinned games; the iOS side of the
/// web /profile page
struct EditProfileView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var adminViewModel: AdminViewModel
    @StateObject private var viewModel = EditProfileViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var pickingFor: ShowcaseList?
    @State private var confirmDiscard = false

    var body: some View {
        Group {
            if viewModel.isLoading {
                CabinetLoadingView("Loading profile")
            } else if let loadError = viewModel.loadError {
                ErrorStateView(loadError) {
                    Task { await viewModel.load() }
                }
            } else {
                form
            }
        }
        .background(Theme.bg)
        .screenTitle("Edit profile")
        // Unsaved edits swap the back button for one that asks first
        .navigationBarBackButtonHidden(viewModel.hasChanges)
        .toolbar {
            if viewModel.hasChanges {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { confirmDiscard = true }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                if viewModel.isSaving {
                    ProgressView()
                } else {
                    Button("Save") { Task { await viewModel.save() } }
                        .fontWeight(.semibold)
                        .disabled(!viewModel.hasChanges)
                }
            }
            if let userId = viewModel.userId {
                ToolbarItem(placement: .secondaryAction) {
                    NavigationLink("View profile") {
                        UserProfileView(userId: userId, userName: viewModel.name)
                    }
                }
            }
        }
        .task { await viewModel.load() }
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await viewModel.uploadAvatar(data)
                } else {
                    viewModel.avatarError = "Couldn’t read that photo."
                }
                photoItem = nil
            }
        }
        // The nav bar and account menu show this picture and name too
        .onChange(of: viewModel.avatarBusy) {
            if !viewModel.avatarBusy { Task { await adminViewModel.checkAdminStatus() } }
        }
        .onChange(of: viewModel.saved) {
            if viewModel.saved { Task { await adminViewModel.checkAdminStatus() } }
        }
        .sheet(item: $pickingFor) { list in
            ShowcaseGamePicker(list: list, viewModel: viewModel)
        }
        .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    private var form: some View {
        List {
            Group {
                Section {
                    VStack(spacing: 14) {
                        ProfileAvatar(
                            url: viewModel.avatarUrl,
                            name: viewModel.name,
                            userId: viewModel.userId ?? "",
                            size: 104,
                            framed: true
                        )
                        if viewModel.avatarBusy {
                            ProgressView()
                                .frame(height: 22)
                        } else {
                            HStack(spacing: 20) {
                                PhotosPicker(selection: $photoItem, matching: .images) {
                                    Text(viewModel.avatarUrl == nil ? "Upload picture" : "Change picture")
                                }
                                if viewModel.avatarUrl != nil {
                                    Button("Remove", role: .destructive) {
                                        Task { await viewModel.removeAvatar() }
                                    }
                                }
                            }
                            .buttonStyle(.ghost)
                            if let picture = authManager.signInPictureURL {
                                Button("Use my sign-in picture") {
                                    Task { await viewModel.copySignInPicture(picture) }
                                }
                                .buttonStyle(.ghost)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .listRowBackground(Color.clear)
                } footer: {
                    if let avatarError = viewModel.avatarError {
                        Text(avatarError)
                            .foregroundStyle(Theme.destructive)
                            .frame(maxWidth: .infinity)
                    }
                }

                Section {
                    TextField("Display name", text: $viewModel.name)
                        .textContentType(.nickname)
                        .onChange(of: viewModel.name) {
                            viewModel.name = String(viewModel.name.prefix(EditProfileViewModel.nameMaxLength))
                        }
                    TextField("Bio", text: $viewModel.bio, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: viewModel.bio) {
                            viewModel.bio = String(viewModel.bio.prefix(EditProfileViewModel.bioMaxLength))
                        }
                } header: {
                    SectionLabel("Profile")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(viewModel.bio.count)/\(EditProfileViewModel.bioMaxLength)")
                        Text("Trophy Rooms and Shiny Radar share your picture, name, bio and social networks. Your trophy room shows all of it to anyone. If you turn on a public Shiny Radar profile, that shows the picture and bio.")
                    }
                }

                Section {
                    ForEach(SocialNetwork.allCases) { network in
                        LabeledContent(network.label) {
                            TextField(network.placeholder, text: handleBinding(network))
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                } header: {
                    SectionLabel("Social networks")
                }

                ForEach(ShowcaseList.allCases) { list in
                    showcaseSection(list)
                }

                if let saveError = viewModel.saveError {
                    Section {
                        Text(saveError).foregroundStyle(Theme.destructive)
                    }
                } else if viewModel.saved && !viewModel.hasChanges {
                    Section {
                        Label("Profile saved", systemImage: "checkmark.circle")
                            .foregroundStyle(Theme.text2)
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .disabled(viewModel.isSaving)
        .sensoryFeedback(.success, trigger: viewModel.saved) { _, saved in saved }
    }

    private func showcaseSection(_ list: ShowcaseList) -> some View {
        let games = viewModel.lists[list] ?? []
        return Section {
            ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                HStack(spacing: 12) {
                    Text("\(index + 1)")
                        .font(Theme.display(15, relativeTo: .subheadline).monospacedDigit())
                        .foregroundStyle(Theme.text3)
                        .frame(width: 22, alignment: .trailing)
                    GameCoverCell(coverUrl: game.coverUrl, title: game.title)
                        .frame(width: 30)
                        // The title next to it already says the name
                        .accessibilityHidden(true)
                    Text(game.title)
                        .lineLimit(2)
                }
            }
            .onMove { from, to in viewModel.lists[list]?.move(fromOffsets: from, toOffset: to) }
            .onDelete { offsets in viewModel.lists[list]?.remove(atOffsets: offsets) }

            if games.count < ShowcaseList.maxGames {
                Button {
                    pickingFor = list
                } label: {
                    Label("Add game", systemImage: "plus")
                }
            }
        } header: {
            HStack {
                SectionLabel(list.title)
                Spacer()
                Text("\(games.count)/\(ShowcaseList.maxGames)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.text3)
            }
        } footer: {
            if games.count > 1 {
                Text("Touch and hold a game to reorder it. Swipe to remove.")
            }
        }
    }

    private func handleBinding(_ network: SocialNetwork) -> Binding<String> {
        Binding(
            get: { viewModel.handles[network] ?? "" },
            set: { viewModel.handles[network] = String($0.prefix(64)) }
        )
    }
}

/// Pick a game for one list: any catalog game for all-time favorites, or
/// the user's own Platinums or collection games
private struct ShowcaseGamePicker: View {
    let list: ShowcaseList
    @ObservedObject var viewModel: EditProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var results: [ProfileGame] = []
    @State private var searching = false

    private var pickedIds: Set<String> { Set((viewModel.lists[list] ?? []).map(\.id)) }

    private var shown: [ProfileGame] {
        let pool: [ProfileGame]
        if list == .allTime {
            pool = results
        } else {
            let term = search.trimmingCharacters(in: .whitespaces)
            pool = (viewModel.candidates[list] ?? []).filter {
                term.isEmpty || $0.title.localizedCaseInsensitiveContains(term)
            }
        }
        return pool.filter { !pickedIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List(shown) { game in
                Button {
                    viewModel.lists[list, default: []].append(game)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        GameCoverCell(coverUrl: game.coverUrl, title: game.title)
                            .frame(width: 36)
                            .accessibilityHidden(true)
                        Text(game.title)
                            .foregroundStyle(Theme.text)
                    }
                }
                .themedGroupedRows()
            }
            .themedGroupedList()
            .overlay {
                if searching {
                    ProgressView()
                } else if shown.isEmpty, viewModel.candidatesFailed.contains(list) {
                    ErrorStateView("Couldn’t load your games.") { Task { await viewModel.loadCandidates() } }
                } else if shown.isEmpty {
                    if list == .allTime && search.trimmingCharacters(in: .whitespaces).isEmpty {
                        EmptyStateView(icon: .search, title: "Search for a game")
                    } else {
                        EmptyStateView(icon: .gamepad, title: "Nothing to add", subtitle: list.emptyCandidatesText)
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .screenTitle(list.title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task(id: search) {
                guard list == .allTime else { return }
                let term = search.trimmingCharacters(in: .whitespaces)
                guard !term.isEmpty else {
                    results = []
                    return
                }
                // Debounce: a newer keystroke cancels this task
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                searching = true
                defer { searching = false }
                let found = await viewModel.search(term)
                guard !Task.isCancelled else { return }
                results = found
            }
        }
    }
}
