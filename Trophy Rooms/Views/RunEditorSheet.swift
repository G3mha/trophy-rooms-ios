import SwiftUI
import Observation

// MARK: - The run as it will be saved

/// A platform as a run's device, with the platforms it also plays
struct RunDevice: Decodable, Identifiable {
    struct Compatibility: Decodable {
        struct PlatformId: Decodable { let id: String }
        let method: PlayMethod?
        let note: String?
        let platform: PlatformId?
    }

    let id: String
    let name: String
    let compatibleWith: [Compatibility]?

    /// How this device plays a release of the platform, when it does
    func compatibility(with platformId: String?) -> Compatibility? {
        compatibleWith?.first { $0.platform?.id == platformId }
    }
}

/// What the run editor edits. Picking another game or release starts over from
/// that release's own platform, played natively, with no copy: the old device,
/// method and copy were picked for the old release.
struct RunDraft {
    private(set) var release: Release?
    var status: RunStatus
    private(set) var deviceId: String?
    var method: PlayMethod?
    var subscription: RunSubscription?
    var copyId: String?
    /// Picked days, as local midnights for the DatePicker
    var startedOn: Date?
    var finishedOn: Date?
    var notes = ""

    /// A new run of a release, or of one still to be picked
    init(release: Release?) {
        status = .PLAYING
        pick(release: release)
    }

    /// A saved run
    init(run: Run) {
        release = run.release
        status = run.status ?? .BACKLOG
        deviceId = run.device?.id
        method = run.method
        subscription = run.subscription
        copyId = run.copy?.id
        // A picked day is saved at 00:00 UTC, so it's read back as that same day
        startedOn = run.startedAt.flatMap { DateFormatting.releaseDay($0) }
        finishedOn = run.finishedAt.flatMap { DateFormatting.releaseDay($0) }
        notes = run.notes ?? ""
    }

    mutating func pick(release: Release?) {
        self.release = release
        deviceId = release?.platform?.id
        method = deviceId == nil ? nil : .NATIVE
        copyId = nil
    }

    /// A game starts on its first release out, as the Game screen does
    mutating func pick(game releases: [Release]) {
        let defaultIds = Set(releases.filter { $0.edition?.isDefault == true }.map(\.id))
        pick(release: Runs.firstReleased(releases, defaultIds: defaultIds))
    }

    /// Any device can be picked; the method follows it
    mutating func pick(device: String?, among devices: [RunDevice]) {
        deviceId = device
        method = Self.method(for: device, platformId: release?.platform?.id, devices: devices)
    }

    /// Native on the release's own platform, else how the device plays it, else none
    static func method(for deviceId: String?, platformId: String?, devices: [RunDevice]) -> PlayMethod? {
        guard let deviceId else { return nil }
        if deviceId == platformId { return .NATIVE }
        return devices.first { $0.id == deviceId }?.compatibility(with: platformId)?.method
    }

    /// The copies a run of the release can be played from: those whose product holds it
    func copies(_ all: [Copy]) -> [Copy] {
        all.filter { copy in copy.product?.releases?.contains { $0.id == release?.id } == true }
    }

    /// The server's rule: only a planned run may leave out where and how it's played
    var isComplete: Bool {
        release != nil && (status == .BACKLOG || (deviceId != nil && method != nil))
    }

    /// createRun's and updateRun's input, less the release. A nil field is sent
    /// as null, which clears it.
    var input: [String: Any] {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields: [String: Any?] = [
            "status": status.rawValue,
            "deviceId": deviceId,
            "method": method?.rawValue,
            "subscription": subscription?.rawValue,
            "copyId": copyId,
            "startedAt": startedOn.map { DateFormatting.releaseDateString($0) },
            "finishedAt": finishedOn.map { DateFormatting.releaseDateString($0) },
            "notes": trimmed.isEmpty ? nil : trimmed,
        ]
        return fields.mapValues { $0 ?? NSNull() }
    }
}

// MARK: - Loading and saving

@Observable
final class RunEditorModel {
    /// A game found by the editor's search, with its releases to pick from
    struct FoundGame: Decodable, Identifiable {
        let id: String
        let title: String?
        let coverUrl: String?
        let releases: [Release]?
    }

    /// The run being edited; nil when starting one
    let run: Run?
    /// Starting a run with no release given: the player searches for a game first
    let picksGame: Bool
    private let gameTitle: String?
    var draft: RunDraft
    /// Nil while loading or when the load failed
    private(set) var devices: [RunDevice]?
    private(set) var devicesFailed = false
    /// Nil until loaded, or when the load failed: then the run keeps its copy
    private(set) var copies: [Copy]?

    var search = ""
    private(set) var found: [FoundGame] = []
    /// The term `found` answers, so a term still being typed isn't "No games found"
    private(set) var searchedTerm = ""
    private(set) var searchFailed = false
    private(set) var pickedGame: FoundGame?

    private(set) var busy = false
    /// The last refused or failed save or delete
    var error: String?

    init(run: Run) {
        self.run = run
        picksGame = false
        gameTitle = run.release?.edition?.game?.title
        draft = RunDraft(run: run)
    }

    init(release: Release?, gameTitle: String?) {
        run = nil
        picksGame = release == nil
        self.gameTitle = gameTitle
        draft = RunDraft(release: release)
    }

    var title: String? { pickedGame?.title ?? gameTitle }
    var releaseCopies: [Copy] { copies.map(draft.copies) ?? [] }
    var term: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSearching: Bool { !term.isEmpty && term != searchedTerm }

    /// The release's own platform and whatever plays it come first; any device can be picked
    var suggestedDevices: [RunDevice] {
        let platformId = draft.release?.platform?.id
        return (devices ?? []).filter { $0.id == platformId || $0.compatibility(with: platformId) != nil }
    }

    var otherDevices: [RunDevice] {
        let suggested = Set(suggestedDevices.map(\.id))
        return (devices ?? []).filter { !suggested.contains($0.id) }
    }

    /// What the device's maker says about playing the release on it
    var compatibilityNote: String? {
        devices?.first { $0.id == draft.deviceId }?.compatibility(with: draft.release?.platform?.id)?.note
    }

    func load() async {
        devicesFailed = false
        async let copies: Void = loadCopies()
        do {
            let response: DevicesResponse = try await fetch(Self.devicesQuery, [:])
            devices = response.platforms ?? []
        } catch {
            if !Self.cancelled(error) { devicesFailed = true }
        }
        await copies
    }

    private func loadCopies() async {
        guard let response: CopiesResponse = try? await fetch(Self.copiesQuery, [:]) else { return }
        copies = response.myCollection ?? []
        // A copy removed since the run was saved reads as none, and saves as none
        if let copyId = draft.copyId, !releaseCopies.contains(where: { $0.id == copyId }) {
            draft.copyId = nil
        }
    }

    func find() async {
        let term = self.term
        // The task restarts when a pushed picker pops back; a picked game needs no search
        guard pickedGame == nil else { return }
        guard !term.isEmpty else {
            found = []
            searchedTerm = ""
            return
        }
        // Waits for a pause in typing; a new keystroke cancels this one
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        do {
            let response: GamesResponse = try await fetch(Self.gamesQuery, ["search": term])
            found = response.games?.edges?.compactMap { $0?.node } ?? []
            searchFailed = false
        } catch {
            guard !Self.cancelled(error) else { return }
            found = []
            searchFailed = true
        }
        searchedTerm = term
    }

    func pick(_ game: FoundGame) {
        pickedGame = game
        draft.pick(game: game.releases ?? [])
    }

    func clearGame() {
        pickedGame = nil
        draft.pick(release: nil)
    }

    /// Saves the run: an edit through updateRun, a new run through the screen's
    /// one shared start. Nil when it was refused or failed, with `error` set.
    func save(through runTick: RunTick?) async -> Run? {
        guard draft.isComplete, let release = draft.release else { return nil }
        busy = true
        defer { busy = false }
        if let run {
            return await write(Self.updateRun, ["id": run.id, "input": draft.input], \.updateRun, or: "Couldn’t save the run.")?.run
        }
        guard let runTick else { return nil }
        let started = await runTick.startRun(
            releaseId: release.id, platformId: release.platform?.id, status: draft.status, fields: draft.input
        )
        // Shown here, not on the screen under the sheet
        if started == nil, let message = runTick.error {
            error = message
            runTick.error = nil
        }
        return started
    }

    /// The viewer's trophy for the run's release after the delete, which may
    /// have moved to another run. Nil when the delete was refused or failed.
    func delete() async -> RunMutationResult? {
        guard let run else { return nil }
        busy = true
        defer { busy = false }
        return await write(Self.deleteRun, ["id": run.id], \.deleteRun, or: "Couldn’t delete the run.")
    }

    private func write(
        _ document: String,
        _ variables: [String: Any],
        _ field: KeyPath<WriteResponse, RunMutationResult?>,
        or fallback: String
    ) async -> RunMutationResult? {
        do {
            let response: WriteResponse = try await fetch(document, variables)
            if let result = response[keyPath: field], result.success == true {
                error = nil
                return result
            }
            error = response[keyPath: field]?.error?.message ?? fallback
        } catch {
            if !Self.cancelled(error) { self.error = error.localizedDescription }
        }
        return nil
    }

    private func fetch<T: Decodable>(_ query: String, _ variables: [String: Any]) async throws -> T {
        try await NetworkService.shared.fetch(query: query, variables: variables)
    }

    private static func cancelled(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    // MARK: Documents

    private static let devicesQuery = """
    query RunDevices {
        platforms {
            id
            name
            compatibleWith { method note platform { id } }
        }
    }
    """

    private static let copiesQuery = """
    query RunCopies {
        myCollection {
            id
            product { id name format region variant releases { id } }
        }
    }
    """

    private static let gamesQuery = """
    query RunGames($search: String!) {
        games(search: $search, first: 8) {
            edges {
                node {
                    id
                    title
                    coverUrl
                    releases {
                        id
                        platform { id name slug }
                        edition { id name isDefault }
                        releaseDates { date region }
                    }
                }
            }
        }
    }
    """

    private static let updateRun = """
    mutation UpdateRun($id: ID!, $input: UpdateRunInput!) {
        updateRun(id: $id, input: $input) {
            success
            error { code message field }
            run { \(Run.fields) }
        }
    }
    """

    private static let deleteRun = """
    mutation DeleteRun($id: ID!) {
        deleteRun(id: $id) {
            success
            error { code message field }
            trophy { id earnedAt user { id } run { id } }
        }
    }
    """

    private struct DevicesResponse: Decodable { let platforms: [RunDevice]? }
    private struct CopiesResponse: Decodable { let myCollection: [Copy]? }

    private struct GamesResponse: Decodable {
        struct Edge: Decodable { let node: FoundGame? }
        struct Connection: Decodable { let edges: [Edge?]? }
        let games: Connection?
    }

    private struct WriteResponse: Decodable {
        let updateRun: RunMutationResult?
        let deleteRun: RunMutationResult?
    }
}

// MARK: - The sheet

/// Creates or edits one run: status, device, method, subscription, copy,
/// dates and notes. Started with no release, the player picks a game and a
/// release first.
struct RunEditorSheet: View {
    enum Outcome {
        case saved(Run)
        /// The run is gone. `trophy` is the viewer's trophy for its release now,
        /// which the delete may have moved to another run or taken.
        case deleted(runId: String, trophy: Trophy?)
    }

    @Environment(\.dismiss) private var dismiss
    @State private var model: RunEditorModel
    @State private var confirmsDelete = false
    private let runTick: RunTick?
    private let onDone: (Outcome) -> Void

    /// Edits a saved run
    init(run: Run, onDone: @escaping (Outcome) -> Void) {
        _model = State(initialValue: RunEditorModel(run: run))
        runTick = nil
        self.onDone = onDone
    }

    /// Starts a run of the release, or of one the player picks when it's nil,
    /// through the screen's one shared start
    init(release: Release?, gameTitle: String?, runTick: RunTick, onDone: @escaping (Outcome) -> Void) {
        _model = State(initialValue: RunEditorModel(release: release, gameTitle: gameTitle))
        self.runTick = runTick
        self.onDone = onDone
    }

    private var planned: Bool { model.draft.status == .BACKLOG }

    var body: some View {
        NavigationStack {
            Group {
                if model.devicesFailed {
                    ErrorStateView("Couldn’t load this run’s options.") { Task { await model.load() } }
                } else if model.devices == nil {
                    CabinetLoadingView("Loading the run")
                } else {
                    form
                }
            }
            .background(Theme.bg)
            .navigationTitle(model.run == nil ? "Start a run" : "Edit run")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(model.busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.busy {
                        ProgressView()
                    } else {
                        Button(model.run == nil ? "Start run" : "Save") { Task { await save() } }
                            .disabled(!model.draft.isComplete || model.devices == nil)
                    }
                }
            }
            .alert("Something went wrong", isPresented: showsError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.error ?? "")
            }
            .confirmationDialog("Delete this run?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete run", role: .destructive) { Task { await delete() } }
            } message: {
                Text("Its ticks and logged sessions go with it. This can’t be undone.")
            }
        }
        .interactiveDismissDisabled(model.busy)
        .task { await model.load() }
    }

    private var showsError: Binding<Bool> {
        Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
    }

    private var form: some View {
        Form {
            Group {
                if model.picksGame {
                    gameSection
                } else if let release = model.draft.release {
                    Section {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.title ?? "")
                                .font(.headline)
                                .foregroundStyle(Theme.text)
                            Text(releaseName(release))
                                .font(.subheadline)
                                .foregroundStyle(Theme.text2)
                        }
                    }
                }

                if model.draft.release != nil {
                    fields
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .disabled(model.busy)
    }

    @ViewBuilder
    private var gameSection: some View {
        Section {
            if let game = model.pickedGame {
                HStack(spacing: 12) {
                    GameCoverCell(coverUrl: game.coverUrl, title: game.title ?? "")
                        .frame(width: 40)
                        .accessibilityHidden(true)
                    Text(game.title ?? "")
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 8)
                    Button("Change") { model.clearGame() }
                        .buttonStyle(.ghost)
                }
                if let releases = game.releases, !releases.isEmpty {
                    Picker("Release", selection: Binding(
                        get: { model.draft.release?.id },
                        set: { id in model.draft.pick(release: releases.first { $0.id == id }) }
                    )) {
                        ForEach(releases) { release in
                            Text(releaseName(release)).tag(Optional(release.id))
                        }
                    }
                } else {
                    Text("No releases yet.")
                        .foregroundStyle(Theme.text3)
                }
            } else {
                TextField("Search for a game", text: $model.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if model.isSearching {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if model.searchFailed {
                    Text("Couldn’t search. Try again in a moment.")
                        .foregroundStyle(Theme.text3)
                } else if !model.term.isEmpty && model.found.isEmpty {
                    Text("No games found.")
                        .foregroundStyle(Theme.text3)
                }
                ForEach(model.found) { game in
                    Button { model.pick(game) } label: { foundRow(game) }
                        .buttonStyle(.plain)
                }
            }
        } header: {
            SectionLabel("Game")
        }
        .task(id: model.search) { await model.find() }
    }

    private func foundRow(_ game: RunEditorModel.FoundGame) -> some View {
        var seen = Set<String>()
        let platforms = (game.releases ?? []).compactMap { $0.platform?.name }.filter { seen.insert($0).inserted }
        return HStack(spacing: 12) {
            GameCoverCell(coverUrl: game.coverUrl, title: game.title ?? "")
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.title ?? "")
                    .foregroundStyle(Theme.text)
                if !platforms.isEmpty {
                    Text(platforms.joined(separator: ", "))
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var fields: some View {
        Section {
            Picker("Status", selection: $model.draft.status) {
                ForEach(RunStatus.allCases, id: \.self) { status in
                    Label(status.label, systemImage: status.icon).tag(status)
                }
            }
        } header: {
            SectionLabel("Status")
        }

        Section {
            Picker("Device", selection: Binding(
                get: { model.draft.deviceId },
                set: { model.draft.pick(device: $0, among: model.devices ?? []) }
            )) {
                Text(planned ? "None yet" : "Pick a device").tag(String?.none)
                if !model.suggestedDevices.isEmpty {
                    Section("Plays this release") {
                        ForEach(model.suggestedDevices) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Section(model.suggestedDevices.isEmpty ? "Devices" : "Other devices") {
                    ForEach(model.otherDevices) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            .pickerStyle(.navigationLink)

            Picker("How you play it", selection: $model.draft.method) {
                Text(planned ? "None yet" : "Pick one").tag(PlayMethod?.none)
                ForEach(PlayMethod.allCases, id: \.self) { method in
                    Text(method.title).tag(Optional(method))
                }
            }

            Picker("Subscription", selection: $model.draft.subscription) {
                Text("None").tag(RunSubscription?.none)
                ForEach(RunSubscription.allCases, id: \.self) { subscription in
                    Text(subscription.label).tag(Optional(subscription))
                }
            }

            if !model.releaseCopies.isEmpty {
                Picker("Copy", selection: $model.draft.copyId) {
                    Text("None").tag(String?.none)
                    ForEach(model.releaseCopies) { copy in
                        Text(copy.product?.name ?? "Copy").tag(Optional(copy.id))
                    }
                }
            }
        } header: {
            SectionLabel("Played on")
        } footer: {
            if let note = model.compatibilityNote {
                Text(note)
            }
        }

        Section {
            dayRow("Started", day: $model.draft.startedOn, in: Date.distantPast...(model.draft.finishedOn ?? .distantFuture))
            dayRow("Finished", day: $model.draft.finishedOn, in: (model.draft.startedOn ?? .distantPast)...Date.distantFuture)
        } header: {
            SectionLabel("Dates")
        }

        Section {
            TextField("Notes", text: $model.draft.notes, axis: .vertical)
                .lineLimit(3...8)
        } header: {
            SectionLabel("Notes")
        }

        if model.run != nil {
            Section {
                Button("Delete run", role: .destructive) { confirmsDelete = true }
                    .foregroundStyle(Theme.destructive)
            }
        }
    }

    /// A toggle for whether the day is set, and the day when it is
    @ViewBuilder
    private func dayRow(_ label: String, day: Binding<Date?>, in range: ClosedRange<Date>) -> some View {
        Toggle(label, isOn: Binding(
            get: { day.wrappedValue != nil },
            set: { on in
                let today = Calendar.current.startOfDay(for: Date())
                day.wrappedValue = on ? min(max(today, range.lowerBound), range.upperBound) : nil
            }
        ))
        if let picked = day.wrappedValue {
            DatePicker(
                "\(label) on",
                selection: Binding(get: { picked }, set: { day.wrappedValue = $0 }),
                in: range,
                displayedComponents: .date
            )
        }
    }

    /// "Nintendo Switch · Deluxe"
    private func releaseName(_ release: Release) -> String {
        [release.platform?.name, release.edition?.name].compactMap { $0 }.joined(separator: " · ")
    }

    private func save() async {
        guard let run = await model.save(through: runTick) else { return }
        onDone(.saved(run))
        dismiss()
    }

    private func delete() async {
        guard let runId = model.run?.id, let result = await model.delete() else { return }
        onDone(.deleted(runId: runId, trophy: result.trophy))
        dismiss()
    }
}
