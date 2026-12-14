import SwiftUI

/// A DLC: its trophy lists on the selected release, with the viewer's ticks in
/// their run of it. Reached by Route, optionally on the release the Game
/// screen had open. Works signed out, without ticks.
struct DLCDetailView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model: DLCDetailViewModel
    @State private var chosenFilter = TrophyFilter.all
    @State private var revealsDescriptions = false
    @State private var hasAppeared = false

    init(dlcId: String, releaseId: String? = nil) {
        _model = State(initialValue: DLCDetailViewModel(id: dlcId, releaseId: releaseId))
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                CabinetLoadingView("Loading DLC", layout: .detail)
            case .failed(let message):
                ErrorStateView(message) { Task { await model.load(signedIn: authManager.isSignedIn) } }
            case .notFound:
                EmptyStateView(icon: .puzzle, title: "DLC not found", subtitle: "This DLC doesn’t exist or has been removed.")
            case .loaded:
                if let dlc = model.dlc {
                    page(dlc)
                }
            }
        }
        .background(Theme.bg)
        .navigationTitle(model.dlc?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if case .loading = model.phase {
                await model.load(signedIn: authManager.isSignedIn)
            }
        }
        // Back from a pushed Game screen: its ticks may have started or changed a run
        .onAppear {
            if hasAppeared, case .loaded = model.phase {
                Task { await model.reloadRuns() }
            }
            hasAppeared = true
        }
        .alert("Something went wrong", isPresented: showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.runTick.error ?? model.error ?? "")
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

    private func refresh() async {
        await model.load(signedIn: authManager.isSignedIn)
        await model.loadRelease(again: true)
    }

    private func page(_ dlc: DLCPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header(dlc)

                if let description = dlc.description, !description.isEmpty {
                    ExpandableText(content: description, lineLimit: 3)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Hairline()
                    SectionLabelRow("Trophies") {
                        if model.sets.contains(where: { ($0.achievements ?? []).contains { !($0.description ?? "").isEmpty } }) {
                            RevealAllButton(reveals: $revealsDescriptions)
                        }
                    }
                    trophies
                }
            }
            .padding()
        }
        .refreshable { await refresh() }
        .task(id: model.releaseId) { await model.loadRelease() }
    }

    private func header(_ dlc: DLCPage) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .bottom, spacing: 16) {
                GameCoverCell(coverUrl: dlc.coverUrl ?? dlc.game?.coverUrl, title: dlc.name ?? "")
                    .frame(width: 120)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(dlc.name ?? "")
                        .font(Theme.display(32, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing: 4) {
                        Text(dlc.type?.displayName ?? "DLC")
                            .foregroundStyle(Theme.text2)
                        if let game = dlc.game, let slug = game.slug {
                            Text("for")
                                .foregroundStyle(Theme.text2)
                            NavigationLink(value: Route.game(slug: slug, releaseId: model.releaseId)) {
                                Text(game.title ?? "")
                                    .foregroundStyle(Theme.text)
                                    .underline(color: Theme.lineStrong)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.subheadline)
                }
            }

            if model.releases.count > 1 {
                releasePicker
            }
        }
    }

    /// "Nintendo Switch · Standard"
    private func label(_ release: Release) -> String {
        [release.platform?.name, release.edition?.name].compactMap { $0 }.joined(separator: " · ")
    }

    private var releasePicker: some View {
        Menu {
            Picker("Release", selection: $model.releaseId) {
                ForEach(model.releases) { release in
                    Text(label(release)).tag(Optional(release.id))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(model.release.map(label) ?? "Release")
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundStyle(Theme.text3)
            }
        }
        .menuStyle(.button)
        .buttonStyle(.secondary)
        .accessibilityLabel("Release")
        .accessibilityValue(model.release.map(label) ?? "")
    }

    @ViewBuilder
    private var trophies: some View {
        let sets = model.sets
        let ticking = model.ticking
        let earned = Set((model.run?.achievements ?? []).compactMap { $0.achievement?.id })
        let earnedAt = Dictionary(
            (model.run?.achievements ?? []).compactMap { tick in
                tick.achievement.flatMap { a in tick.earnedAt?.asDate.map { (a.id, $0) } }
            },
            uniquingKeysWith: { first, _ in first }
        )

        if model.signedIn, model.runsFailed {
            // The game screen's note, retry included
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

        if ticking, model.releaseRuns.count > 1 {
            let label = model.run.map { Runs.label($0, among: model.releaseRuns) }
            Menu {
                Picker("Run", selection: Binding(get: { model.run?.id }, set: { model.pickedRunId = $0 })) {
                    if model.run == nil {
                        Text("Pick a run").tag(String?.none)
                    }
                    ForEach(model.releaseRuns) { run in
                        Text(Runs.label(run, among: model.releaseRuns)).tag(Optional(run.id))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(label ?? "Pick a run")
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(Theme.text3)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.secondary)
            .accessibilityLabel("Run")
            .accessibilityValue(label ?? "")
        }

        if ticking, Runs.holdsTrophy(model.run, model.myTrophy), let date = model.myTrophy?.earnedAt?.displayDate {
            Text("Trophy earned \(date)")
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
        }

        if sets.isEmpty {
            Text("None of this DLC’s lists are linked to this release.")
                .font(.subheadline)
                .foregroundStyle(Theme.text3)
        } else if let error = model.listsError {
            HStack(alignment: .firstTextBaseline) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text3)
                Spacer(minLength: 8)
                Button("Try again") { Task { await model.loadRelease() } }
                    .buttonStyle(.ghost)
                    .frame(minHeight: 44)
            }
        } else if let gating = model.gatingIds {
            let rowsBySet = sets.map { set in
                (set, (set.achievements ?? []).map { DLCLists.row($0, in: set, earned: earned, ticking: ticking) })
            }
            let counted = rowsBySet.flatMap(\.1).filter { $0.tier != .PLATINUM }
            if ticking, !counted.isEmpty {
                Totals(trophies: counted)
            }

            if ticking {
                TrophyFilterPicker(filter: $chosenFilter)
            }

            ForEach(rowsBySet, id: \.0.id) { set, rows in
                VStack(alignment: .leading, spacing: 4) {
                    Text(set.title ?? "")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    if !gating.contains(set.id) {
                        Text("Doesn’t count toward the trophy")
                            .font(.footnote)
                            .foregroundStyle(Theme.text3)
                    }
                    list(rows, ticking: ticking, earnedAt: earnedAt)
                }
                .padding(.top, 8)
            }
        } else {
            CabinetLoadingView("Loading trophies")
        }
    }

    @ViewBuilder
    private func list(_ rows: [Achievement], ticking: Bool, earnedAt: [String: Date]) -> some View {
        let filter = ticking ? chosenFilter : .all
        let visible = rows.filter(filter.shows)
        if visible.isEmpty {
            Text(rows.isEmpty ? "No trophies in this list yet." : filter.emptyText)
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
                        // The backend awards the Platinum, so it shows without a tick
                        canToggle: ticking && achievement.tier != .PLATINUM,
                        revealsDescription: revealsDescriptions,
                        onToggle: { Task { await model.toggle(achievement.id) } },
                        earnedAt: earnedAt[achievement.id]
                    )
                    .disabled(model.runTick.pending.contains(achievement.id))
                }
            }
        }
    }
}

/// The DLC's trophy count once, in the display font, over the tier bar
private struct Totals: View {
    let trophies: [Achievement]

    private var completed: Int { trophies.filter { $0.isCompleted == true }.count }

    private var tiers: [TierProgress.Tier] {
        [AchievementTier.GOLD, .SILVER, .BRONZE].map { tier in
            let inTier = trophies.filter { ($0.tier ?? .BRONZE) == tier }
            return TierProgress.Tier(tier: tier, earned: inTier.filter { $0.isCompleted == true }.count, total: inTier.count)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(completed) / \(trophies.count)")
                    .font(Theme.display(34, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Theme.text)
                Text("trophies earned")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(completed) of \(trophies.count) trophies earned")

            TierProgress(tiers: tiers, showsEarned: true)
        }
    }
}
