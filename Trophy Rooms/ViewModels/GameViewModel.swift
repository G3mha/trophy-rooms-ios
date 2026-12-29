import Foundation
import Observation

/// The Game screen's data. Anyone gets the game, its holders and the selected
/// release's lists; a signed-in viewer also gets their runs, copies and
/// buylist entries. Ticks and run starts go through the screen's one RunTick.
@Observable
final class GameViewModel {
    enum Phase {
        case loading, loaded, notFound
        case failed(String)
    }

    let slug: String
    private let routeReleaseId: String?
    private let routeRunId: String?

    private(set) var phase = Phase.loading
    private(set) var game: CatalogGame?
    /// The newest trophy of each holder, newest first; the API stops at 50
    private(set) var holders: [Trophy] = []
    private(set) var signedIn = false
    /// The viewer's runs of the game, most recently updated first
    private(set) var runs: [Run] = []
    /// Their runs didn't load, so a tick can't tell which run it belongs to
    private(set) var runsFailed = false
    /// From the game query on: until the runs are in, a run another screen started may be missing
    @ObservationIgnored private let runLoads = RunLoads()
    /// Nil until loaded, or when the load failed
    private(set) var copies: [Copy]?
    private var buylist: [BuylistEntry]?
    /// The release shown. Picked once the runs are in, so later changes to the
    /// runs don't switch it, then by the release picker.
    var releaseId: String?
    /// The run picked in the switcher, or the one a first tick started
    var pickedRunId: String?
    private var loadedLists: Release?
    private(set) var listsError: String?
    /// The viewer's trophy per release, as the lists and the ticks last gave it
    private var trophies: [String: Trophy] = [:]
    /// A buylist write on its way
    private(set) var isWriting = false
    /// The last refused or failed buylist write, for the screen to show
    var error: String?
    let runTick = RunTick()

    init(slug: String, releaseId: String?, runId: String?) {
        self.slug = slug
        routeReleaseId = releaseId
        routeRunId = runId
    }

    // MARK: - What the screen shows

    var releases: [Release] { game?.editions?.flatMap { $0.releases ?? [] } ?? [] }
    var release: Release? { releases.first { $0.id == releaseId } }
    /// The selected release with its lists; nil while they load
    var lists: Release? { loadedLists?.id == releaseId ? loadedLists : nil }
    var isLoadingLists: Bool { release != nil && lists == nil && listsError == nil }
    var ticking: Bool { signedIn && !runsFailed }
    /// The selected release's runs, oldest first
    var releaseRuns: [Run] { Runs.of(runs, releaseId: releaseId) }
    /// The run ticks go to; nil until the viewer has a run of the release that isn't dropped
    var run: Run? { Runs.selected(runs, releaseId: releaseId, picked: [pickedRunId, routeRunId]) }
    var myTrophy: Trophy? { releaseId.flatMap { trophies[$0] } }
    /// The viewer's copies of products that hold the selected release
    var releaseCopies: [Copy]? {
        copies?.filter { copy in copy.product?.releases?.contains { $0.id == releaseId } == true }
    }
    /// Nil when the buylist didn't load, so the screen can't offer to add or remove
    var isOnBuylist: Bool? { buylist.map { entries in entries.contains { $0.release?.id == releaseId } } }

    // MARK: - Loading

    /// `quietly`: a reload the viewer didn't ask for keeps a failure to itself
    func load(signedIn: Bool, quietly: Bool = false) async {
        self.signedIn = signedIn
        async let holders: Void = loadHolders()
        await loadGame(quietly: quietly)
        await holders
    }

    private func loadGame(quietly: Bool) async {
        let reloadsRuns = signedIn
        if reloadsRuns { runLoads.begin() }
        defer { if reloadsRuns { runLoads.end() } }
        if game == nil { phase = .loading }
        if !quietly { error = nil }
        do {
            let response: GameResponse = try await fetch(Self.gameQuery, ["slug": slug])
            guard let game = response.game else {
                phase = .notFound
                return
            }
            // The default release comes from the viewer's runs, so wait for them
            if signedIn {
                async let runs: Void = loadRuns(gameId: game.id)
                async let copies: Void = loadCopies()
                async let buylist: Void = loadBuylist()
                _ = await (runs, copies, buylist)
            }
            // Cut short: the next appearance loads again, rather than tick without the runs
            guard !Task.isCancelled else { return }
            self.game = game
            if releaseId == nil {
                releaseId = Runs.selectedRelease(game.editions ?? [], picked: routeReleaseId, runs: runs)?.id
            }
            phase = .loaded
        } catch {
            guard !Self.cancelled(error) else { return }
            if game == nil {
                phase = .failed(error.localizedDescription)
            } else if !quietly {
                self.error = error.localizedDescription
            }
        }
    }

    func loadHolders() async {
        let response: HoldersResponse? = try? await fetch(Self.holdersQuery, ["slug": slug])
        if let response { holders = response.game?.trophyHolders ?? [] }
    }

    private func loadRuns(gameId: String) async {
        do {
            let response: RunsResponse = try await fetch(Self.runsQuery, ["gameId": gameId])
            runs = response.myRuns ?? []
            runsFailed = false
        } catch {
            // A cut-short load keeps the runs it had (a first load stops in loadGame).
            // An account change mid-request isn't a cut-short task, so it still counts as failed.
            if !Task.isCancelled { runsFailed = true }
        }
    }

    private func loadCopies() async {
        let response: CopiesResponse? = try? await fetch(Self.copiesQuery, [:])
        copies = response.map { $0.myCollection ?? [] }
    }

    private func loadBuylist() async {
        let response: BuylistResponse? = try? await fetch(Self.buylistQuery, [:])
        buylist = response.map { $0.myBuylist ?? [] }
    }

    /// The selected release's lists and the viewer's trophy for it
    func loadLists() async {
        guard let id = releaseId else { return }
        listsError = nil
        do {
            let response: ReleaseResponse = try await fetch(Self.listsQuery, ["id": id])
            // The viewer picked another release meanwhile: saving this would hide that one's lists
            guard releaseId == id else { return }
            guard let release = response.release else {
                listsError = "This release isn’t in the catalog anymore."
                return
            }
            trophies[id] = release.myTrophy
            loadedLists = release
        } catch {
            if releaseId == id, !Self.cancelled(error) { listsError = error.localizedDescription }
        }
    }

    // MARK: - Writes

    /// Ticks or unticks an achievement on the selected run. The first tick on a
    /// release starts a PLAYING run on its own platform, through the one shared start.
    func toggle(_ achievementId: String) async {
        guard ticking, let releaseId else { return }
        // What the viewer saw when they tapped
        let earned = self.run?.achievements?.contains { $0.achievement?.id == achievementId } != true
        // A reload on its way may bring a run another screen started: tick into
        // that one rather than start a second
        await runLoads.settled()
        guard ticking, self.releaseId == releaseId else { return }
        var runId = self.run?.id
        if runId == nil { runId = await start(.PLAYING)?.id }
        guard let runId, let result = await runTick.tick(achievementId: achievementId, earned: earned, runId: runId) else { return }
        save(result.run)
        let moved = result.trophy?.run?.id != trophies[releaseId]?.run?.id
        trophies[releaseId] = result.trophy
        // The holders list doesn't see a trophy the tick added, moved or took
        if moved { await loadHolders() }
    }

    private func start(_ status: RunStatus) async -> Run? {
        guard ticking, let release, let platformId = release.platform?.id,
              let run = await runTick.startRun(releaseId: release.id, platformId: platformId, status: status) else { return nil }
        save(run)
        pickedRunId = run.id
        return run
    }

    /// The run editor saved a run. A new one is picked, so ticks go to it.
    func saved(_ run: Run) {
        if !runs.contains(where: { $0.id == run.id }) { pickedRunId = run.id }
        save(run)
    }

    /// The run editor deleted a run. The trophy it held may have moved to
    /// another run of its release, or gone.
    func deleted(runId: String, trophy: Trophy?) async {
        guard let releaseId = runs.first(where: { $0.id == runId })?.release?.id else { return }
        runs.removeAll { $0.id == runId }
        if pickedRunId == runId { pickedRunId = nil }
        let moved = trophy?.run?.id != trophies[releaseId]?.run?.id
        trophies[releaseId] = trophy
        if moved { await loadHolders() }
    }

    func addToBuylist() async {
        guard let releaseId,
              let item = await write(Self.addToBuylist, ["input": ["releaseId": releaseId]], \.addToBuylist, or: "Couldn’t add it to your buylist.")?.item
        else { return }
        buylist?.append(item)
    }

    func removeFromBuylist() async {
        guard let itemId = buylist?.first(where: { $0.release?.id == releaseId })?.id,
              await write(Self.removeFromBuylist, ["id": itemId], \.removeFromBuylist, or: "Couldn’t remove it from your buylist.") != nil
        else { return }
        buylist?.removeAll { $0.id == itemId }
    }

    /// The add-a-copy flow added a copy
    func copyAdded(_ copy: Copy) {
        copies?.insert(copy, at: 0)
    }

    private func save(_ run: Run) {
        if let index = runs.firstIndex(where: { $0.id == run.id }) {
            runs[index] = run
        } else {
            runs.insert(run, at: 0)
        }
    }

    /// Sends a write and returns its result when the server took it; otherwise sets `error`
    private func write<Result: WriteResult>(
        _ document: String,
        _ variables: [String: Any],
        _ field: KeyPath<WriteResponse, Result?>,
        or fallback: String
    ) async -> Result? {
        isWriting = true
        error = nil
        defer { isWriting = false }
        do {
            let response: WriteResponse = try await fetch(document, variables)
            let result = response[keyPath: field]
            if let result, result.success == true {
                return result
            }
            error = result?.error?.message ?? fallback
        } catch {
            if !Self.cancelled(error) { self.error = error.localizedDescription }
        }
        return nil
    }

    private func fetch<T: Decodable>(_ query: String, _ variables: [String: Any]) async throws -> T {
        try await NetworkService.shared.fetch(query: query, variables: variables)
    }

    /// The screen went away, or the account changed mid-request: nothing to report
    private static func cancelled(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    // MARK: - Documents

    private static let gameQuery = """
    query GamePage($slug: String!) {
        game(slug: $slug) {
            id
            slug
            title
            description
            coverUrl
            developer
            publisher
            genre
            firstReleaseDate
            achievementCount
            trophyCount
            editions {
                id
                name
                isDefault
                releases {
                    id
                    coverUrl
                    platform { id name slug }
                    edition { id name }
                    releaseDates { date region }
                }
            }
            dlcs { id name coverUrl }
            relations {
                id
                kind
                fromGame { id slug title }
                toGame { id slug title }
            }
        }
    }
    """

    private static let holdersQuery = """
    query GameHolders($slug: String!) {
        game(slug: $slug) {
            id
            trophyHolders(first: 50) { id earnedAt user { id name avatarUrl } }
        }
    }
    """

    private static let listsQuery = """
    query ReleaseLists($id: ID!) {
        release(id: $id) {
            id
            myTrophy { id earnedAt user { id } run { id } }
            gatingAchievementSets { id achievementCount game { id } }
            achievementSets {
                id
                title
                type
                visibility
                createdByMe
                achievementCount
                game { id }
                achievements { id title description iconUrl tier earnedPercent }
            }
        }
    }
    """

    private static let runsQuery = """
    query GameRuns($gameId: ID!) {
        myRuns(gameId: $gameId) { \(Run.fields) }
    }
    """

    private static let copiesQuery = """
    query GameCopies {
        myCollection {
            id
            product { id name format region variant releases { id } }
        }
    }
    """

    private static let buylistQuery = """
    query GameBuylist {
        myBuylist { id release { id } }
    }
    """

    private static let addToBuylist = """
    mutation AddReleaseToBuylist($input: AddToBuylistInput!) {
        addToBuylist(input: $input) {
            success
            error { code message field }
            item { id release { id } }
        }
    }
    """

    private static let removeFromBuylist = """
    mutation RemoveReleaseFromBuylist($id: ID!) {
        removeFromBuylist(id: $id) {
            success
            error { code message field }
        }
    }
    """

    // MARK: - Responses

    private struct GameResponse: Decodable { let game: CatalogGame? }
    private struct ReleaseResponse: Decodable { let release: Release? }
    private struct RunsResponse: Decodable { let myRuns: [Run]? }
    private struct CopiesResponse: Decodable { let myCollection: [Copy]? }
    private struct BuylistResponse: Decodable { let myBuylist: [BuylistEntry]? }

    /// Game.trophyHolders is a non-null list, so it stays out of CatalogGame
    private struct HoldersResponse: Decodable {
        struct Holders: Decodable { let trophyHolders: [Trophy] }
        let game: Holders?
    }

    /// A buylist item as this screen needs it: which release it is
    struct BuylistEntry: Decodable {
        let id: String
        let release: Release?
    }

    struct BuylistWrite: Decodable, WriteResult {
        let success: Bool?
        let error: MutationError?
        let item: BuylistEntry?
    }

    struct WriteResponse: Decodable {
        let addToBuylist: BuylistWrite?
        let removeFromBuylist: BuylistWrite?
    }
}

/// What every mutation answers with
protocol WriteResult {
    var success: Bool? { get }
    var error: MutationError? { get }
}
