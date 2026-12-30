import SwiftUI

/// The viewer's runs in status tabs, to tap or swipe between. Each row opens
/// the Game screen on its release and run; the pencil opens the run editor.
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
                CabinetLoadingView("Loading library", layout: .filteredRows)
            }
        }
        .background(Theme.bg)
        .navigationBar(title: "Library") {
            if model.runs?.isEmpty == false {
                SortMenu(sort: $sort)
            }
        }
        .navigationDestination(isPresented: $showSyncs) { AccountView(showSyncs: true) }
        .toolbar {
            if authManager.isSignedIn {
                ToolbarItem(placement: .topBarLeading) {
                    BarButtons {
                        NavigationLink(destination: PlayJournalView()) {
                            Image(systemName: "calendar.badge.clock").barIcon()
                        }
                        .accessibilityLabel("Play journal")
                        NavigationLink(destination: AccountView(showSyncs: true)) {
                            Image(systemName: "arrow.triangle.2.circlepath").barIcon()
                        }
                        .accessibilityLabel("Sync games")
                    }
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
        TabPager(selection: $model.status, tabs: LibraryViewModel.statuses) { status in
            page(status, of: runs)
        }
        .pinnedControls {
            ScrollViewReader { bar in
                FilterBarContainer {
                    ForEach(LibraryViewModel.statuses, id: \.self) { status in
                        FilterPill(
                            title: status.label,
                            count: model.count(status),
                            isSelected: model.status == status,
                            color: Theme.text
                        ) {
                            Motion.animate(.snappy(duration: 0.25)) {
                                model.status = status
                            }
                        }
                    }
                }
                // The last tabs start off screen, so a swipe to one brings it into view
                .onChange(of: model.status) { _, status in
                    Motion.animate(.snappy(duration: 0.25)) {
                        bar.scrollTo(status, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func page(_ status: RunStatus, of runs: [Run]) -> some View {
        let shown = model.shown(status, sort)

        if shown.isEmpty {
            EmptyStateView(icon: status.emptyStateIcon, title: "No \(status.label.lowercased()) runs")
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

/// A run: the game, "Platform, Run N", where and how it's played when that's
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
        let number = ofRelease.count > 1 ? Runs.label(run, among: ofRelease) : nil
        // The logo shows the platform; VoiceOver hears it here, on the edit button
        let place = [release?.platform?.name, number].compactMap { $0 }.joined(separator: ", ")

        HStack(spacing: 8) {
            if let slug = game?.slug {
                NavigationLink(value: Route.game(slug: slug, releaseId: release?.id, runId: run.id)) {
                    content(title: title, number: number)
                }
                .buttonStyle(.plain)
            } else {
                content(title: title, number: number)
            }

            Button("Edit \(title), \(place)", systemImage: "pencil", action: onEdit)
                .buttonStyle(.icon)
        }
        .padding(.vertical, 10)
    }

    private func content(title: String, number: String?) -> some View {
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
                    .platformIcons([run.release?.platform].compactMap { $0 })
                if let number {
                    Text(number)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
                // "on [Switch 2], backward compatible"
                if let elsewhere = Runs.playedElsewhere(run) {
                    HStack(spacing: 0) {
                        Text("on ")
                        PlatformIcon(slug: elsewhere.device.slug ?? "", name: elsewhere.device.name, size: 14)
                        if let method = elsewhere.method {
                            Text(", \(method)")
                        }
                    }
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
