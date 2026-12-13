import SwiftUI

/// Brings the viewer's Steam games in as Steam copies and runs, with their
/// Steam achievement unlocks ticked. Opened from Account settings and the library.
struct SteamSyncView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = SteamSyncViewModel()
    @State private var showSync = false

    var body: some View {
        Group {
            if let results = model.results {
                summary(results)
            } else if let preview = model.preview {
                switch preview.status {
                case "NOT_CONNECTED":
                    EmptyStateView(
                        icon: "link",
                        title: "Connect Steam first",
                        subtitle: "Connect your Steam account in Connected accounts in Account settings, then come back here to bring in your games.",
                        actionTitle: "Open Account settings"
                    ) { showSync = true }
                case "NO_GAMES":
                    EmptyStateView(
                        icon: "gamecontroller",
                        title: "Steam didn’t share any games",
                        subtitle: "In Steam, open your profile’s privacy settings and set Game details to Public. Then try again.",
                        actionTitle: "Try again"
                    ) { Task { await model.load() } }
                default:
                    games(preview)
                }
            } else if let error = model.loadError {
                ErrorStateView(error) { Task { await model.load() } }
            } else {
                CabinetLoadingView("Loading your Steam games")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .navigationTitle("Steam sync")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showSync) { AccountView() }
        .alert("Something went wrong", isPresented: Binding(
            get: { model.syncError != nil },
            set: { if !$0 { model.syncError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.syncError ?? "")
        }
        // Again on return from Sync, where Steam may have been connected
        .task {
            if model.results == nil { await model.load() }
        }
    }

    private func games(_ preview: SteamSyncPreview) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !model.fresh.isEmpty {
                    heading("New games", count: model.fresh.count)
                    ForEach(Array(model.fresh.enumerated()), id: \.element.id) { index, game in
                        if index > 0 { Hairline() }
                        let picked = model.picks.contains(game.appId)
                        Button { model.toggle(game.appId) } label: {
                            SteamGameRow(game: game) {
                                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(picked ? Theme.text : Theme.text2)
                                    .frame(width: 28)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isSyncing)
                        .accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }

                if !model.synced.isEmpty {
                    heading("Already synced", count: model.synced.count)
                        .padding(.top, model.fresh.isEmpty ? 0 : 12)
                    ForEach(Array(model.synced.enumerated()), id: \.element.id) { index, game in
                        if index > 0 { Hairline() }
                        SteamGameRow(
                            game: game,
                            note: game.playedSinceSync ? "Played since your last sync, so it syncs again" : nil
                        )
                    }
                }

                if !preview.unmatched.isEmpty {
                    Hairline().padding(.top, 24)
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("They aren’t in our PC catalog yet, or Steam sells them as a bundle of several games.")
                                .font(.footnote)
                                .foregroundStyle(Theme.text3)
                                .padding(.vertical, 8)
                            ForEach(preview.unmatched) { game in
                                Text(game.name)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text2)
                                    .padding(.vertical, 6)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } label: {
                        Text(preview.unmatched.count == 1 ? "1 game we couldn’t match" : "\(preview.unmatched.count) games we couldn’t match")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    }
                    .padding(.vertical, 12)
                }
            }
            .padding(.horizontal)
        }
        .contentMargins(.bottom, 24, for: .scrollContent)
        .safeAreaInset(edge: .bottom) { syncBar }
    }

    private var syncBar: some View {
        let count = model.toSync.count
        return VStack(spacing: 8) {
            Button {
                Task { await model.sync() }
            } label: {
                HStack(spacing: 8) {
                    if let progress = model.progress {
                        ProgressView().tint(Theme.bg)
                        Text("Synced \(progress.done) of \(progress.total)")
                            .monospacedDigit()
                    } else {
                        Text(count == 0 ? "Pick games to sync" : count == 1 ? "Sync 1 game" : "Sync \(count) games")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(count == 0 || model.isSyncing)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(Theme.bg)
        .overlay(alignment: .top) { Hairline() }
    }

    private func summary(_ results: [SteamSyncResult.Game]) -> some View {
        let failed = results.filter { $0.error != nil }
        let synced = results.count - failed.count
        let ticked = results.reduce(0) { $0 + $1.ticked }
        let trophies = results.filter(\.trophyEarned).count

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(synced == 1 ? "Synced 1 game" : "Synced \(synced) games")
                    .font(Theme.display(22, relativeTo: .title2))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 6)
                Text(ticked == 1 ? "1 achievement ticked" : "\(ticked) achievements ticked")
                    .padding(.vertical, 10)
                Hairline()
                Text(trophies == 1 ? "1 trophy earned" : "\(trophies) trophies earned")
                    .padding(.vertical, 10)

                if !failed.isEmpty {
                    Text(failed.count == 1 ? "Couldn’t sync 1 game" : "Couldn’t sync \(failed.count) games")
                        .font(Theme.display(22, relativeTo: .title2))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 28)
                        .padding(.bottom, 6)
                    ForEach(Array(failed.enumerated()), id: \.element.id) { index, result in
                        if index > 0 { Hairline() }
                        (Text(model.names[result.appId] ?? "App \(result.appId)").foregroundStyle(Theme.text)
                            + Text(": \(result.error ?? "")").foregroundStyle(Theme.text3))
                            .padding(.vertical, 10)
                    }
                }

                VStack(spacing: 12) {
                    // Back to wherever sync was opened from: the library or the Sync screen
                    Button { dismiss() } label: {
                        Text("Done").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    Button { Task { await model.syncMore() } } label: {
                        Text("Sync more games").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.secondary)
                }
                .padding(.top, 24)
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }

    private func heading(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Theme.display(22, relativeTo: .title2))
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            Text("\(count)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.text3)
        }
        .padding(.top, 16)
        .padding(.bottom, 6)
    }
}

/// A Steam game: an optional pick mark, the cover we matched, Steam's name and
/// its playtime, or a note in its place
private struct SteamGameRow<Mark: View>: View {
    let game: SteamSyncGame
    var note: String?
    @ViewBuilder var mark: () -> Mark

    var body: some View {
        HStack(spacing: 12) {
            mark()
            GameCoverCell(coverUrl: game.coverUrl, title: game.name)
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                Text(note ?? Self.played(game))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    static func played(_ game: SteamSyncGame) -> String {
        let minutes = game.playtimeMinutes
        if minutes == 0 { return "Not played" }
        let time: String
        if minutes < 60 {
            time = minutes == 1 ? "1 minute" : "\(minutes) minutes"
        } else {
            let hours = Int((Double(minutes) / 60).rounded())
            time = hours == 1 ? "1 hour" : "\(hours) hours"
        }
        guard let last = game.lastPlayedAt.flatMap(DateFormatting.relative) else { return time }
        return "\(time), last played \(last)"
    }
}

extension SteamGameRow where Mark == EmptyView {
    init(game: SteamSyncGame, note: String? = nil) {
        self.init(game: game, note: note) { EmptyView() }
    }
}
