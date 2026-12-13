import SwiftUI

/// The list, sync bar and summary Xbox and PlayStation sync share. Each
/// platform's screen supplies its title and what to show for a status other
/// than READY.
struct ConsoleSyncView<NotReady: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: ConsoleSyncViewModel
    let title: String
    let unmatchedNote: String
    /// Bumped by the parent to load again, e.g. after signing in with Xbox
    var reload: Int = 0
    @ViewBuilder let notReady: (_ status: String, _ retry: @escaping () -> Void) -> NotReady

    init(
        platform: ConsoleSyncPlatform,
        title: String,
        unmatchedNote: String,
        reload: Int = 0,
        @ViewBuilder notReady: @escaping (_ status: String, _ retry: @escaping () -> Void) -> NotReady
    ) {
        _model = State(initialValue: ConsoleSyncViewModel(platform: platform))
        self.title = title
        self.unmatchedNote = unmatchedNote
        self.reload = reload
        self.notReady = notReady
    }

    var body: some View {
        Group {
            if let results = model.results {
                summary(results)
            } else if let preview = model.preview {
                if preview.status == "READY" {
                    games(preview)
                } else {
                    notReady(preview.status) { Task { await model.load() } }
                }
            } else if let error = model.loadError {
                ErrorStateView(error) { Task { await model.load() } }
            } else {
                CabinetLoadingView("Loading your games")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Something went wrong", isPresented: Binding(
            get: { model.syncError != nil },
            set: { if !$0 { model.syncError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.syncError ?? "")
        }
        .task(id: reload) {
            if model.results == nil { await model.load() }
        }
    }

    private var noun: (one: String, many: String) { model.platform.noun }

    private func count(_ n: Int, _ one: String, _ many: String) -> String {
        n == 1 ? "1 \(one)" : "\(n) \(many)"
    }

    private func games(_ preview: ConsoleSyncPreview) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !model.fresh.isEmpty {
                    heading("New games", count: model.fresh.count)
                    ForEach(Array(model.fresh.enumerated()), id: \.element.id) { index, game in
                        if index > 0 { Hairline() }
                        let picked = model.picks.contains(game.id)
                        Button { model.toggle(game.id) } label: {
                            ConsoleGameRow(game: game, noun: noun) {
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
                        ConsoleGameRow(
                            game: game,
                            noun: noun,
                            note: game.playedSinceSync ? "Played since your last sync, so it syncs again" : nil
                        )
                    }
                }

                if !preview.unmatched.isEmpty {
                    Hairline().padding(.top, 24)
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(unmatchedNote)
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
                        Text("\(count(preview.unmatched.count, "game", "games")) we couldn’t match")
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
        let picked = model.toSync.count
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
                        Text(picked == 0 ? "Pick games to sync" : "Sync \(count(picked, "game", "games"))")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(picked == 0 || model.isSyncing)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(Theme.bg)
        .overlay(alignment: .top) { Hairline() }
    }

    private func summary(_ results: [ConsoleSyncResult.Game]) -> some View {
        let failed = results.filter { $0.error != nil }
        let synced = results.count - failed.count
        let ticked = results.reduce(0) { $0 + $1.ticked }
        let trophies = results.filter(\.trophyEarned).count

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Synced \(count(synced, "game", "games"))")
                    .font(Theme.display(22, relativeTo: .title2))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 6)
                Text("\(count(ticked, noun.one, noun.many)) ticked")
                    .padding(.vertical, 10)
                Hairline()
                Text("\(count(trophies, "trophy", "trophies")) earned")
                    .padding(.vertical, 10)

                if !failed.isEmpty {
                    Text("Couldn’t sync \(count(failed.count, "game", "games"))")
                        .font(Theme.display(22, relativeTo: .title2))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 28)
                        .padding(.bottom, 6)
                    ForEach(Array(failed.enumerated()), id: \.element.id) { index, result in
                        if index > 0 { Hairline() }
                        (Text(model.names[result.id] ?? result.id).foregroundStyle(Theme.text)
                            + Text(": \(result.error ?? "")").foregroundStyle(Theme.text3))
                            .padding(.vertical, 10)
                    }
                }

                VStack(spacing: 12) {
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

/// A console title: an optional pick mark, the cover we matched, the
/// platform's name, and how far along it is, or a note in its place
private struct ConsoleGameRow<Mark: View>: View {
    let game: ConsoleSyncGame
    let noun: (one: String, many: String)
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
                Text(note ?? progress)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var progress: String {
        let done = "\(game.earned) of \(game.total) \(game.total == 1 ? noun.one : noun.many)"
        guard let last = game.lastPlayedAt.flatMap(DateFormatting.relative) else { return done }
        return "\(done), last played \(last)"
    }
}

extension ConsoleGameRow where Mark == EmptyView {
    init(game: ConsoleSyncGame, noun: (one: String, many: String), note: String? = nil) {
        self.init(game: game, noun: noun, note: note) { EmptyView() }
    }
}
