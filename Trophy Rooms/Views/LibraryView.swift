import SwiftUI

/// The viewer's runs in status tabs. Each row opens the Game screen on its
/// release and run; the pencil opens the run editor.
struct LibraryView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = LibraryViewModel()
    @State private var showAuth = false
    @State private var editing: Run?
    @State private var showSyncs = false
    @AppStorage("library_runSort") private var sort = LibraryViewModel.Sort.updated

    var body: some View {
        Group {
            if !authManager.isSignedIn {
                SignInPrompt(icon: .library, message: "Sign in to see your library") {
                    showAuth = true
                }
            } else if let runs = model.runs {
                if runs.isEmpty {
                    EmptyStateView(
                        icon: .library,
                        title: "Your library is empty",
                        subtitle: "Add games from the catalog, or sync them from Steam, Xbox, PlayStation or RetroAchievements.",
                        actionTitle: "Sync games",
                        action: { showSyncs = true }
                    )
                } else {
                    library(runs)
                }
            } else if let error = model.loadError {
                ErrorStateView(error) { Task { await model.load() } }
            } else {
                CabinetLoadingView("Loading library")
            }
        }
        .background(Theme.bg)
        .navigationBar(title: "Library")
        .navigationDestination(isPresented: $showSyncs) { AccountView(showSyncs: true) }
        .toolbar {
            if authManager.isSignedIn {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(destination: PlayJournalView()) {
                        Image(systemName: "calendar.badge.clock")
                    }
                    .accessibilityLabel("Play journal")
                }
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(destination: AccountView(showSyncs: true)) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    .accessibilityLabel("Sync games")
                }
            }
            if model.runs?.isEmpty == false {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort by", selection: $sort) {
                            ForEach(LibraryViewModel.Sort.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Sort")
                    .accessibilityValue(sort.title)
                }
            }
        }
        .sheet(isPresented: $showAuth) {
            AuthView()
        }
        .sheet(item: $editing) { run in
            RunEditorSheet(run: run) { model.apply($0) }
        }
        // Again on every return, so ticks made on the Game screen show here
        .task {
            if authManager.isSignedIn {
                await model.load()
            }
        }
    }

    private func library(_ runs: [Run]) -> some View {
        let shown = model.shown(sort)

        return VStack(spacing: 0) {
            FilterBarContainer {
                ForEach(LibraryViewModel.statuses, id: \.self) { status in
                    FilterPill(
                        title: status.label,
                        count: model.count(status),
                        isSelected: model.status == status,
                        color: Theme.text
                    ) {
                        model.status = status
                    }
                }
            }

            if shown.isEmpty {
                EmptyStateView(icon: model.status.emptyStateIcon, title: "No \(model.status.label.lowercased()) runs")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, run in
                            if index > 0 {
                                Hairline()
                            }
                            LibraryRunRow(run: run, allRuns: runs) { editing = run }
                        }
                    }
                    .padding(.horizontal)
                }
                .contentMargins(.bottom, 100, for: .scrollContent)
                .refreshable {
                    await model.load()
                }
            }
        }
    }
}

/// A run: the game, "Platform · Run N", where and how it's played when that's
/// news, and its progress
private struct LibraryRunRow: View {
    let run: Run
    let allRuns: [Run]
    let onEdit: () -> Void

    var body: some View {
        let release = run.release
        let game = release?.edition?.game
        let title = game?.title ?? ""
        let ofRelease = Runs.of(allRuns, releaseId: release?.id)
        let place = [release?.platform?.name, ofRelease.count > 1 ? Runs.label(run, among: ofRelease) : nil]
            .compactMap { $0 }
            .joined(separator: " · ")

        HStack(spacing: 8) {
            if let slug = game?.slug {
                NavigationLink(value: Route.game(slug: slug, releaseId: release?.id, runId: run.id)) {
                    content(title: title, place: place)
                }
                .buttonStyle(.plain)
            } else {
                content(title: title, place: place)
            }

            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.text2)
            .accessibilityLabel("Edit \(title), \(place)")
        }
        .padding(.vertical, 10)
    }

    private func content(title: String, place: String) -> some View {
        let ticked = run.progress?.ticked ?? 0
        let total = run.progress?.total ?? 0

        return HStack(spacing: 12) {
            GameCoverCell(coverUrl: run.release?.coverUrl ?? run.release?.edition?.game?.coverUrl, title: title)
                .frame(width: 48)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                if !place.isEmpty {
                    Text(place)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
                if let playedOn = Runs.playedOn(run) {
                    Text(playedOn)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
                if total > 0 {
                    ProgressBar(progress: Float(ticked) / Float(total), label: "Trophies earned")
                        .frame(maxWidth: 160)
                        .padding(.top, 2)
                    Text("\(ticked) / \(total) trophies")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.text3)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}
