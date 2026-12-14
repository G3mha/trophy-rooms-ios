import SwiftUI

/// A game: the selected release's trophies with the viewer's ticks, their runs
/// and copies, the holders, DLC and related games. Reached by slug through
/// Route, optionally on a release and one of the viewer's runs of it.
struct GameView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var adminViewModel: AdminViewModel
    @State private var model: GameViewModel
    @State private var editor: EditorTarget?
    @State private var hasAppeared = false
    // Up here, so Show all can sit on the Trophies label's row
    @State private var revealsDescriptions = false

    init(slug: String, releaseId: String? = nil, runId: String? = nil) {
        _model = State(initialValue: GameViewModel(slug: slug, releaseId: releaseId, runId: runId))
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                CabinetLoadingView("Loading game", layout: .detail)
            case .failed(let message):
                ErrorStateView(message) { Task { await model.load(signedIn: authManager.isSignedIn) } }
            case .notFound:
                EmptyStateView(icon: .gamepad, title: "Game not found", subtitle: "This game doesn’t exist or has been removed.")
            case .loaded:
                if let game = model.game {
                    page(game)
                }
            }
        }
        .background(Theme.bg)
        .navigationTitle(model.game?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // TRUSTED can edit a game's details, editions, releases and DLC; deletes inside are ADMIN-only
            if adminViewModel.canAccessAdmin, let game = model.game {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { AdminGameView(id: game.id) } label: {
                        Label("Edit in admin", systemImage: "slider.horizontal.3")
                    }
                }
            }
        }
        .task {
            // Once: coming back from a pushed screen keeps the picks
            if case .loading = model.phase {
                await model.load(signedIn: authManager.isSignedIn)
            }
        }
        // Back from a pushed screen: a DLC tick may have moved this game's trophy line
        .onAppear {
            if hasAppeared, case .loaded = model.phase {
                Task { await refresh(quietly: true) }
            }
            hasAppeared = true
        }
        .alert("Something went wrong", isPresented: showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.runTick.error ?? model.error ?? "")
        }
        .sheet(item: $editor) { target in
            if let run = target.run {
                RunEditorSheet(run: run, onDone: apply)
            } else {
                RunEditorSheet(release: model.release, gameTitle: model.game?.title, runTick: model.runTick, onDone: apply)
            }
        }
    }

    private func apply(_ outcome: RunEditorSheet.Outcome) {
        switch outcome {
        case .saved(let run):
            model.saved(run)
        case .deleted(let runId, let trophy):
            Task { await model.deleted(runId: runId, trophy: trophy) }
        }
    }

    private var showsError: Binding<Bool> {
        Binding(
            get: { model.runTick.error != nil || model.error != nil },
            set: { shown in
                if !shown {
                    model.runTick.error = nil
                    model.error = nil
                }
            }
        )
    }

    private func refresh(quietly: Bool = false) async {
        await model.load(signedIn: authManager.isSignedIn, quietly: quietly)
        await model.loadLists()
    }

    private func page(_ game: CatalogGame) -> some View {
        let board = model.lists.map { Board(lists: $0, run: model.run, ticking: model.ticking) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                GameHeader(model: model, game: game)

                if let description = game.description, !description.isEmpty {
                    ExpandableText(content: description, lineLimit: 3)
                }

                if let board, board.platinum != nil || board.total > 0 {
                    if board.total > 0 {
                        Totals(board: board, ticking: model.ticking)
                    }
                    PlatinumBlock(model: model, board: board, game: game)
                }

                // Without the viewer's runs, "Start a run" could start a second one
                if model.ticking, model.release != nil {
                    YourPlay(model: model) { editor = EditorTarget(run: $0) }
                }

                if let copies = model.releaseCopies, !copies.isEmpty {
                    Block(label: "Your copies") {
                        ForEach(Array(copies.enumerated()), id: \.element.id) { index, copy in
                            if index > 0 {
                                Hairline()
                            }
                            NavigationLink(value: Route.product(id: copy.product?.id ?? "")) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(copy.product?.name ?? "Copy")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.text)
                                    if let line = copy.product?.line, !line.isEmpty {
                                        Text(line)
                                            .font(.footnote)
                                            .foregroundStyle(Theme.text3)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(copy.product == nil)
                        }
                    }
                }

                Block(label: "Trophies") {
                    trophies(board)
                } accessory: {
                    if board?.hasDescriptions == true {
                        RevealAllButton(reveals: $revealsDescriptions)
                    }
                }

                if let dlcs = game.dlcs, !dlcs.isEmpty {
                    Block(label: "DLC") {
                        ForEach(Array(dlcs.enumerated()), id: \.element.id) { index, dlc in
                            if index > 0 {
                                Hairline()
                            }
                            NavigationLink(value: Route.dlc(id: dlc.id, releaseId: model.releaseId)) {
                                HStack(spacing: 12) {
                                    GameCoverCell(coverUrl: dlc.coverUrl, title: dlc.name ?? "DLC")
                                        .frame(width: 48)
                                        .accessibilityHidden(true)
                                    Text(dlc.name ?? "DLC")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.text)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                InfoRows(label: "Details", rows: details(game))
                InfoRows(label: "Related", rows: related(game))
            }
            .padding()
        }
        .refreshable { await refresh() }
        .task(id: model.releaseId) {
            if model.lists == nil {
                await model.loadLists()
            }
        }
    }

    @ViewBuilder
    private func trophies(_ board: Board?) -> some View {
        if model.signedIn, model.runsFailed {
            HStack(alignment: .firstTextBaseline) {
                Text("Couldn’t load your runs, so ticking is off.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text3)
                Spacer(minLength: 8)
                Button("Try again") { Task { await refresh() } }
                    .buttonStyle(.ghost)
                    .frame(minHeight: 44)
            }
        }

        if model.ticking, model.releaseRuns.count > 1 {
            // A bordered menu, like the release picker above
            Menu {
                Picker("Run", selection: Binding(get: { model.run?.id }, set: { model.pickedRunId = $0 })) {
                    if model.run == nil {
                        Text("Pick a run").tag(String?.none)
                    }
                    ForEach(model.releaseRuns) { run in
                        Text(runLabel(run)).tag(Optional(run.id))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(model.run.map(runLabel) ?? "Pick a run")
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(Theme.text3)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.secondary)
            .accessibilityLabel("Run")
            .accessibilityValue(model.run.map(runLabel) ?? "")
        }

        if model.release == nil {
            Text("No trophies yet.")
                .font(.subheadline)
                .foregroundStyle(Theme.text3)
        } else if let error = model.listsError {
            HStack(alignment: .firstTextBaseline) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text3)
                Spacer(minLength: 8)
                Button("Try again") { Task { await model.loadLists() } }
                    .buttonStyle(.ghost)
                    .frame(minHeight: 44)
            }
        } else if let board {
            if board.total == 0 && board.extra.isEmpty {
                Text("No trophies yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text3)
            } else {
                TrophyLists(
                    board: board,
                    ticking: model.ticking,
                    pending: model.runTick.pending,
                    revealsDescriptions: revealsDescriptions
                ) { id in
                    Task { await model.toggle(id) }
                }
            }
        } else {
            CabinetLoadingView("Loading trophies")
        }
    }

    /// "Run 2 · started Mar 3, 2026 · Nintendo Switch"
    private func runLabel(_ run: Run) -> String {
        [
            Runs.label(run, among: model.releaseRuns),
            // A start date is a picked day saved at 00:00 UTC, so it reads like a release date
            run.startedAt.map { "started \(DateFormatting.releaseDate($0))" },
            run.device?.name,
        ].compactMap { $0 }.joined(separator: " · ")
    }

    private func details(_ game: CatalogGame) -> [InfoRows.Row] {
        [("Publisher", game.publisher), ("Genre", game.genre)].compactMap { term, value in
            value.map { InfoRows.Row(id: term, term: term, value: $0, slug: nil) }
        }
    }

    /// fromGame is a remake of, or based on, toGame; this game is one of the two
    private func related(_ game: CatalogGame) -> [InfoRows.Row] {
        (game.relations ?? []).compactMap { relation in
            let isFrom = relation.fromGame?.id == game.id
            guard let other = isFrom ? relation.toGame : relation.fromGame else { return nil }
            let term = relation.kind == .REMAKE_OF ? (isFrom ? "Remake of" : "Remade as") : (isFrom ? "Based on" : "Fan work")
            return InfoRows.Row(id: relation.id, term: term, value: other.title ?? "", slug: other.slug)
        }
    }
}

// MARK: - The selected release's lists

/// The selected release's lists as the screen shows them, with the selected run's ticks
private struct Board {
    struct ExtraList: Identifiable {
        let list: CatalogAchievementSet
        let achievements: [Achievement]
        var id: String { list.id }
    }

    /// The gating lists' trophies without the Platinum, best tier first
    let trophies: [Achievement]
    /// The Platinum stands for the release's trophy: the backend awards it, so it's neither ticked nor counted
    let platinum: CatalogAchievement?
    /// The lists that don't gate the trophy
    let extra: [ExtraList]
    /// When the selected run earned each achievement
    let earnedAt: [String: Date]
    let hasDescriptions: Bool

    init(lists: Release, run: Run?, ticking: Bool) {
        let ticks = run?.achievements ?? []
        let earned = Set(ticks.compactMap { $0.achievement?.id })
        var dates: [String: Date] = [:]
        for tick in ticks {
            if let id = tick.achievement?.id, let date = tick.earnedAt?.asDate {
                dates[id] = date
            }
        }
        earnedAt = dates

        // The shared AchievementRow takes the old Achievement, so the ticks ride on isCompleted
        func shown(_ achievement: CatalogAchievement, in set: CatalogAchievementSet) -> Achievement {
            Achievement(
                id: achievement.id,
                title: achievement.title ?? "",
                description: achievement.description,
                iconUrl: achievement.iconUrl,
                tier: achievement.tier,
                isCompleted: ticking ? earned.contains(achievement.id) : nil,
                earnedPercent: achievement.earnedPercent,
                achievementSetId: set.id
            )
        }

        let gatingIds = Set((lists.gatingAchievementSets ?? []).map(\.id))
        let sets = lists.achievementSets ?? []
        let gating = sets.filter { gatingIds.contains($0.id) }
        let all = gating.flatMap { set in (set.achievements ?? []).map { shown($0, in: set) } }
        platinum = gating.flatMap { $0.achievements ?? [] }.first { $0.tier == .PLATINUM }
        trophies = [AchievementTier.GOLD, .SILVER, .BRONZE].flatMap { tier in all.filter { ($0.tier ?? .BRONZE) == tier } }
        extra = sets.filter { !gatingIds.contains($0.id) }.map { set in
            ExtraList(list: set, achievements: (set.achievements ?? []).map { shown($0, in: set) })
        }
        hasDescriptions = sets.contains { set in (set.achievements ?? []).contains { !($0.description ?? "").isEmpty } }
    }

    var total: Int { trophies.count }
    var completed: Int { trophies.filter { $0.isCompleted == true }.count }

    var tiers: [TierProgress.Tier] {
        [AchievementTier.GOLD, .SILVER, .BRONZE].map { tier in
            let inTier = trophies.filter { ($0.tier ?? .BRONZE) == tier }
            return TierProgress.Tier(tier: tier, earned: inTier.filter { $0.isCompleted == true }.count, total: inTier.count)
        }
    }
}

// MARK: - Sections

/// A block of the page: a hairline, its small label (with a control beside
/// it, if any), then its rows
private struct Block<Content: View, Accessory: View>: View {
    let label: String
    let content: Content
    let accessory: Accessory

    init(label: String, @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory) {
        self.label = label
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Hairline()
            SectionLabelRow(label) { accessory }
            content
        }
    }
}

extension Block where Accessory == EmptyView {
    init(label: String, @ViewBuilder content: () -> Content) {
        self.init(label: label, content: content, accessory: { EmptyView() })
    }
}

private struct GameHeader: View {
    @Bindable var model: GameViewModel
    let game: CatalogGame
    @State private var addingCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .bottom, spacing: 16) {
                GameCoverCell(coverUrl: model.release?.coverUrl ?? game.coverUrl, title: game.title ?? "")
                    .frame(width: 120)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(game.title ?? "")
                        .font(Theme.display(32, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    }
                }
            }

            if model.releases.count > 1 || (model.signedIn && (model.isOnBuylist != nil || model.release != nil)) {
                FlowLayout(spacing: 10) {
                    if model.releases.count > 1 {
                        releasePicker
                    }
                    if model.signedIn, model.release != nil {
                        Button {
                            addingCopy = true
                        } label: {
                            Label("Add to collection", systemImage: "plus")
                        }
                        .buttonStyle(.secondary)
                    }
                    if model.signedIn, let isOnBuylist = model.isOnBuylist {
                        buylist(isOnBuylist)
                    }
                }
            }
        }
        .sheet(isPresented: $addingCopy) {
            // Opens on the release shown; its own products come first
            AddCopyFlow(releaseId: model.releaseId) { outcome in
                if case .added(let copy) = outcome { model.copyAdded(copy) }
            }
        }
    }

    /// "Nintendo · 2017 · Nintendo Switch, Wii U"
    private var meta: String {
        var seen = Set<String>()
        let platforms = model.releases.compactMap { $0.platform?.name }.filter { seen.insert($0).inserted }
        return [game.developer, game.firstReleaseDate.map { String($0.prefix(4)) }, platforms.joined(separator: ", ")]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// "Nintendo Switch · Standard", grouped by edition
    private var releasePicker: some View {
        let editions = game.editions ?? []
        let label = model.release.map { release in
            [release.platform?.name, editions.first { $0.releases?.contains { $0.id == release.id } == true }?.name]
                .compactMap { $0 }
                .joined(separator: " · ")
        }
        return Menu {
            Picker("Release", selection: $model.releaseId) {
                ForEach(editions) { edition in
                    Section {
                        ForEach(edition.releases ?? []) { release in
                            Text([release.platform?.name, edition.name].compactMap { $0 }.joined(separator: " · "))
                                .tag(Optional(release.id))
                        }
                    } header: {
                        if editions.count > 1 {
                            Text(edition.name ?? "")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(label ?? "Release")
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundStyle(Theme.text3)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.secondary)
        .accessibilityLabel("Release")
        .accessibilityValue(label ?? "")
    }

    @ViewBuilder
    private func buylist(_ isOnBuylist: Bool) -> some View {
        Group {
            if isOnBuylist {
                Menu {
                    Button("Remove from buylist", systemImage: "trash", role: .destructive) {
                        Task { await model.removeFromBuylist() }
                    }
                } label: {
                    Label("On your buylist", systemImage: "cart.fill")
                }
                .menuStyle(.button)
            } else {
                Button {
                    Task { await model.addToBuylist() }
                } label: {
                    Label("Add to buylist", systemImage: "cart")
                }
            }
        }
        .buttonStyle(.secondary)
        .disabled(model.isWriting)
    }
}

/// The release's trophy count once, in the display font, over the tier bar
private struct Totals: View {
    let board: Board
    let ticking: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ticking ? "\(board.completed) / \(board.total)" : "\(board.total)")
                    .font(Theme.display(34, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Theme.text)
                Text(ticking ? "trophies earned" : "trophies")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ticking ? "\(board.completed) of \(board.total) trophies earned" : "\(board.total) trophies")

            TierProgress(tiers: board.tiers, showsEarned: ticking)
        }
    }
}

/// The release's trophy: its art in the platinum frame, where the selected run
/// stands, and who holds it
private struct PlatinumBlock: View {
    let model: GameViewModel
    let board: Board
    let game: CatalogGame
    // Hidden like every trophy description, so it can't spoil anything
    @State private var showsDescription = false

    /// The trophy shows as the selected run's only when that run holds it
    private var holds: Bool { Runs.holdsTrophy(model.run, model.myTrophy) }

    private var line: String? {
        let (total, left) = (board.total, board.total - board.completed)
        if !model.ticking {
            return total > 0 ? "Earn every trophy" : nil
        }
        if holds {
            return model.myTrophy?.earnedAt?.displayDate.map { "Earned \($0)" } ?? "Earned"
        }
        guard total > 0 else { return nil }
        return left == 0 ? "All earned" : left == 1 ? "1 trophy to go" : "\(left) trophies to go"
    }

    var body: some View {
        // The frame stays dark until the player has earned something toward it
        let dim = model.ticking && board.completed == 0 && !holds
        let description = board.platinum?.description ?? ""

        Block(label: "Platinum") {
            HStack(spacing: 16) {
                GameCoverCell(
                    coverUrl: board.platinum?.iconUrl ?? model.release?.coverUrl ?? game.coverUrl,
                    title: game.title ?? "",
                    aspectRatio: 1,
                    cornerRadius: 3
                )
                .frame(width: 90)
                .saturation(dim ? 0 : 1)
                .colorMultiply(dim ? Color(white: 0.6) : .white)
                .padding(3)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Theme.platinum, lineWidth: 1)
                )
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(board.platinum?.title ?? "Platinum")
                            .font(Theme.display(22, relativeTo: .title2))
                            .foregroundStyle(Theme.text)
                        if !description.isEmpty {
                            Button {
                                Motion.animate(.easeInOut(duration: 0.15)) { showsDescription.toggle() }
                            } label: {
                                Image(systemName: showsDescription ? "eye.slash" : "eye")
                                    .font(.caption)
                                    .foregroundStyle(Theme.text2)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(showsDescription ? "Hide description" : "Show description")
                        }
                    }
                    if showsDescription {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(Theme.text2)
                    }
                    if let line {
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    }
                }
            }

            if !model.holders.isEmpty {
                Holders(holders: model.holders)
            }
        }
    }
}

private struct Holders: View {
    let holders: [Trophy]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // trophyHolders stops at the API's cap of 50
            Text(holders.count >= 50 ? "50+ holders" : holders.count == 1 ? "1 holder" : "\(holders.count) holders")
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
                .padding(.bottom, 4)
            ForEach(holders.prefix(5)) { trophy in
                NavigationLink(value: Route.user(id: trophy.user.id)) {
                    HStack(spacing: 10) {
                        ProfileAvatar(url: trophy.user.avatarUrl, name: trophy.user.name, userId: trophy.user.id, size: 24)
                        Text(playerDisplayName(trophy.user.name, id: trophy.user.id))
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if let date = trophy.earnedAt?.displayDate {
                            Text(date)
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(Theme.text3)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// What the run editor opens on: a run, or nil for a new run of the selected release
private struct EditorTarget: Identifiable {
    let run: Run?
    var id: String { run?.id ?? "new" }
}

/// The viewer's runs of the game, each opening the run editor, and a new run
/// of the selected release
private struct YourPlay: View {
    let model: GameViewModel
    let onEdit: (Run?) -> Void

    var body: some View {
        Block(label: "Your play") {
            ForEach(Array(model.runs.enumerated()), id: \.element.id) { index, run in
                if index > 0 {
                    Hairline()
                }
                row(run)
            }

            Button {
                onEdit(nil)
            } label: {
                Label("Start a run", systemImage: "plus")
            }
            .buttonStyle(.secondary)
        }
    }

    private func row(_ run: Run) -> some View {
        let ofRelease = Runs.of(model.runs, releaseId: run.release?.id)
        let name = [
            run.release?.platform?.name,
            run.release?.edition?.name,
            ofRelease.count > 1 ? Runs.label(run, among: ofRelease) : nil,
        ].compactMap { $0 }.joined(separator: " · ")
        // "Playing · on PlayStation 5, backward compatible"
        let line = [run.status?.label, Runs.playedOn(run)].compactMap { $0 }.joined(separator: " · ")
        // Only the selected release's trophy is loaded, and the Platinum block already dates the selected run's
        let trophyDate = run.id != model.run?.id && Runs.holdsTrophy(run, model.myTrophy)
            ? model.myTrophy?.earnedAt?.displayDate
            : nil

        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                if !line.isEmpty {
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
                if let trophyDate {
                    Text("Trophy earned \(trophyDate)")
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 8)
            Button {
                onEdit(run)
            } label: {
                Image(systemName: "pencil")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.text2)
            .accessibilityLabel("Edit \(name)")
        }
        .frame(minHeight: 44)
    }
}

/// The gating trophies, then the lists that don't count toward the trophy
private struct TrophyLists: View {
    let board: Board
    let ticking: Bool
    let pending: Set<String>
    let revealsDescriptions: Bool
    let onToggle: (String) -> Void
    @EnvironmentObject private var authManager: AuthManager
    @State private var reportingListId: String?
    @State private var chosenFilter = TrophyFilter.all

    // Only a signed-in player has anything earned to filter by
    private var filter: TrophyFilter { ticking ? chosenFilter : .all }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if ticking {
                TrophyFilterPicker(filter: $chosenFilter)
            }

            if board.total > 0 {
                rows(board.trophies)
            }

            ForEach(board.extra) { extra in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(extra.list.title ?? "")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        if canReport(extra.list) {
                            Menu {
                                Button("Report", systemImage: "flag") { reportingListId = extra.list.id }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .foregroundStyle(Theme.text2)
                            .accessibilityLabel("More")
                        }
                    }
                    Text("Doesn’t count toward the trophy")
                        .font(.footnote)
                        .foregroundStyle(Theme.text3)
                    rows(extra.achievements)
                }
                .padding(.top, 8)
            }
        }
        .sheet(item: Binding(get: { reportingListId.map(ListId.init) }, set: { reportingListId = $0?.id })) { list in
            ReportSheet(target: .list, targetId: list.id)
        }
    }

    private struct ListId: Identifiable { let id: String }

    /// Only a public custom list somebody else made can be reported
    private func canReport(_ list: CatalogAchievementSet) -> Bool {
        authManager.isSignedIn && list.type == .CUSTOM && list.visibility == .PUBLIC && list.createdByMe == false
    }

    @ViewBuilder
    private func rows(_ achievements: [Achievement]) -> some View {
        let visible = achievements.filter(filter.shows)
        if visible.isEmpty {
            Text(achievements.isEmpty ? "No trophies in this list yet." : filter.emptyText)
                .font(.subheadline)
                .foregroundStyle(Theme.text3)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, achievement in
                    if index > 0 {
                        Hairline()
                    }
                    AchievementRow(
                        achievement: achievement,
                        tracksProgress: ticking,
                        // The backend awards the Platinum, so an extra list shows it without a tick
                        canToggle: ticking && achievement.tier != .PLATINUM,
                        revealsDescription: revealsDescriptions,
                        onToggle: { onToggle(achievement.id) },
                        earnedAt: board.earnedAt[achievement.id]
                    )
                    .disabled(pending.contains(achievement.id))
                }
            }
        }
    }
}

/// Term and value rows under a label; nothing when there are no rows. A row
/// with a slug links to that game.
private struct InfoRows: View {
    struct Row: Identifiable {
        let id: String
        let term: String
        let value: String
        let slug: String?
    }

    let label: String
    let rows: [Row]

    var body: some View {
        if !rows.isEmpty {
            Block(label: label) {
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text(row.term)
                            .foregroundStyle(Theme.text2)
                        Spacer(minLength: 8)
                        if let slug = row.slug {
                            NavigationLink(value: Route.game(slug: slug)) {
                                Text(row.value)
                                    .foregroundStyle(Theme.text)
                                    .underline(color: Theme.lineStrong)
                                    .multilineTextAlignment(.trailing)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(row.value)
                                .foregroundStyle(Theme.text)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    .font(.subheadline)
                    .frame(minHeight: 32)
                }
            }
        }
    }
}
