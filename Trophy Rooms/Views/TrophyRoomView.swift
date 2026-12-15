import SwiftUI

/// The viewer's trophies and the runs they're working through
struct TrophyRoomView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = TrophyRoomViewModel()
    @State private var showAuth = false

    var body: some View {
        Group {
            if !authManager.isSignedIn {
                SignInPrompt(icon: .trophy, message: "Sign in to view your Trophy Room") {
                    showAuth = true
                }
            } else {
                switch model.phase {
                case .loading:
                    CabinetLoadingView("Loading your trophies", layout: .rows)
                case .failed(let message):
                    ErrorStateView(message) { Task { await model.load() } }
                case .loaded:
                    content
                }
            }
        }
        .background(Theme.bg)
        .navigationBar(title: "Trophy Room")
        .sheet(isPresented: $showAuth) {
            AuthView()
        }
        .task(id: authManager.userId) {
            if authManager.isSignedIn {
                await model.load()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let inProgress = model.inProgress
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                FlowLayout(spacing: 28) {
                    Stat(value: model.totals?.trophyCount ?? 0, label: "Platinums")
                    Stat(value: model.totals?.achievementCount ?? 0, label: "Trophies")
                    Stat(value: model.totals?.gamesPlayedCount ?? 0, label: "Games")
                }

                if model.trophies.isEmpty && inProgress.isEmpty {
                    Text("Tick a trophy on a game and it shows up here.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text3)
                }

                if !model.trophies.isEmpty {
                    TrophySection("Platinums", count: model.trophies.count) {
                        ForEach(Array(model.trophies.enumerated()), id: \.element.id) { index, trophy in
                            if index > 0 {
                                Hairline()
                            }
                            PlatinumRow(trophy: trophy)
                        }
                    }
                }

                if !inProgress.isEmpty {
                    TrophySection("In progress", count: inProgress.count) {
                        ForEach(Array(inProgress.enumerated()), id: \.element.id) { index, run in
                            if index > 0 {
                                Hairline()
                            }
                            RunRow(run: run, runsOfRelease: Runs.of(model.runs, releaseId: run.release?.id))
                        }
                    }
                }
            }
            .padding()
        }
        .contentMargins(.bottom, 100, for: .scrollContent)
        .refreshable { await model.load(reportsFailure: true) }
        .alert("Couldn’t refresh", isPresented: Binding(get: { model.refreshError != nil }, set: { if !$0 { model.refreshError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.refreshError ?? "")
        }
    }
}

/// A big number over its label
private struct Stat: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(Theme.display(28, relativeTo: .title).monospacedDigit())
                .foregroundStyle(Theme.text)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.text3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }
}

/// A heading with its count on the same line, over rows
private struct TrophySection<Content: View>: View {
    let title: String
    let count: Int
    @ViewBuilder let content: Content

    init(_ title: String, count: Int, @ViewBuilder content: () -> Content) {
        self.title = title
        self.count = count
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(Theme.display(22, relativeTo: .title2))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text("\(count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.text3)
            }
            .padding(.bottom, 6)
            content
        }
    }
}

/// A game's cover, name and platform, as every row here starts
private struct GameLine: View {
    let game: GameRef?
    let coverUrl: String?
    var platforms: [Platform] = []
    let line: String
    let detail: String?

    var body: some View {
        HStack(spacing: 12) {
            GameCoverCell(coverUrl: coverUrl ?? game?.coverUrl, title: game?.title ?? "")
                .frame(width: 48)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(game?.title ?? "")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .platformIcons(platforms)
                if !line.isEmpty {
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
                if let detail {
                    Text(detail)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.text3)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct PlatinumRow: View {
    let trophy: Trophy

    var body: some View {
        let game = trophy.release?.edition?.game
        let line = trophy.earnedAt?.displayDate.map { "Earned \($0)" } ?? ""
        row(game: game, line: line)
    }

    private var platforms: [Platform] { [trophy.release?.platform].compactMap { $0 } }

    @ViewBuilder
    private func row(game: GameRef?, line: String) -> some View {
        if let slug = game?.slug {
            NavigationLink(value: Route.game(slug: slug, releaseId: trophy.release?.id, runId: trophy.run?.id)) {
                GameLine(game: game, coverUrl: nil, platforms: platforms, line: line, detail: nil)
            }
            .buttonStyle(.plain)
        } else {
            GameLine(game: game, coverUrl: nil, platforms: platforms, line: line, detail: nil)
        }
    }
}

/// A run's game with its platform and how far along it is. Also on profiles.
struct RunRow: View {
    let run: Run
    /// The viewer's runs of the release, to number this one; empty on another player's profile
    let runsOfRelease: [Run]
    /// Another player's run can't be opened on the Game screen, only its release
    var opensRun = true

    var body: some View {
        let game = run.release?.edition?.game
        let name = runsOfRelease.count > 1 ? Runs.label(run, among: runsOfRelease) : ""
        let ticked = run.progress?.ticked ?? 0
        let total = run.progress?.total ?? 0
        let content = VStack(alignment: .leading, spacing: 0) {
            GameLine(
                game: game,
                coverUrl: run.release?.coverUrl,
                platforms: [run.release?.platform].compactMap { $0 },
                line: name,
                detail: total > 0 ? "\(ticked) / \(total)" : nil
            )
            // Under the text, like the library's: full width it would read as a second line over the next row's
            ProgressBar(progress: Float(TrophyRoomRows.fraction(run)))
                .frame(maxWidth: 160)
                .padding(.leading, 60)
                .padding(.bottom, 10)
                .accessibilityHidden(true)
        }
        if let slug = game?.slug {
            NavigationLink(value: Route.game(slug: slug, releaseId: run.release?.id, runId: opensRun ? run.id : nil)) {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }
}
