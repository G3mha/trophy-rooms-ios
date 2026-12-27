import Foundation
import Observation

/// A DLC with the releases it applies to and its trophy lists. Releases,
/// achievementSets and the game's editions are what the screen needs to pick a
/// release; CatalogDLC leaves out the non-null lists, so this has its own shape.
struct DLCPage: Decodable, Identifiable {
    struct ParentGame: Decodable {
        let id: String
        let slug: String?
        let title: String?
        let coverUrl: String?
        let editions: [Edition]?
    }

    let id: String
    let name: String?
    let type: DLCType?
    let description: String?
    let coverUrl: String?
    let game: ParentGame?
    /// Sold for it, in an Edition that includes it, or linked by a list the viewer can see
    let releases: [Release]
    let achievementSets: [CatalogAchievementSet]
}

/// Which of a DLC's lists show on a release, and how its rows look
enum DLCLists {
    /// The lists linked to the release. A list ticks only in runs of a release it's linked to.
    static func sets(_ sets: [CatalogAchievementSet], on releaseId: String?) -> [CatalogAchievementSet] {
        guard let releaseId else { return [] }
        return sets.filter { set in set.releases?.contains { $0.id == releaseId } == true }
    }

    /// The shared trophy row reads the old Achievement, so a tick rides on isCompleted
    static func row(_ achievement: CatalogAchievement, in set: CatalogAchievementSet, earned: Set<String>, ticking: Bool) -> Achievement {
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
}

/// The DLC screen's data. Anyone gets the DLC and its lists; a signed-in viewer
/// also gets their runs of the game. Ticks go to the run of the selected
/// release, through the screen's one RunTick, and the first one starts it.
@Observable
final class DLCDetailViewModel {
    enum Phase {
        case loading, loaded, notFound
        case failed(String)
    }

    let id: String
    private let routeReleaseId: String?

    private(set) var phase = Phase.loading
    private(set) var dlc: DLCPage?
    private(set) var signedIn = false
    /// The viewer's runs of the parent game, most recently updated first
    private(set) var runs: [Run] = []
    /// Their runs didn't load, so a tick can't tell which run it belongs to
    private(set) var runsFailed = false
    /// From the DLC query on: until the runs are in, a run another screen started may be missing
    @ObservationIgnored private let runLoads = RunLoads()
    /// The release shown: picked once the runs are in, then by the release picker
    var releaseId: String?
    /// The run picked in the switcher, or the one a first tick started
    var pickedRunId: String?
    /// The lists that gate the selected release's trophy; nil while they load
    private(set) var gatingIds: Set<String>?
    private(set) var listsError: String?
    private var loadedFor: String?
    private var trophy: Trophy?
    /// The last refused or failed write the screen hasn't shown
    var error: String?
    let runTick = RunTick()

    init(id: String, releaseId: String?) {
        self.id = id
        routeReleaseId = releaseId
    }

    // MARK: - What the screen shows

    var releases: [Release] { dlc?.releases ?? [] }
    var release: Release? { releases.first { $0.id == releaseId } }
    var ticking: Bool { signedIn && !runsFailed && release != nil }
    var releaseRuns: [Run] { Runs.of(runs, releaseId: releaseId) }
    /// The run ticks go to; nil until the viewer has a run of the release that isn't dropped
    var run: Run? { Runs.selected(runs, releaseId: releaseId, picked: [pickedRunId]) }
    var sets: [CatalogAchievementSet] { DLCLists.sets(dlc?.achievementSets ?? [], on: releaseId) }
    /// The viewer's trophy for the selected release, when its lists have loaded
    var myTrophy: Trophy? { gatingIds == nil ? nil : trophy }

    // MARK: - Loading

    func load(signedIn: Bool) async {
        self.signedIn = signedIn
        if signedIn { runLoads.begin() }
        defer { if signedIn { runLoads.end() } }
        if dlc == nil { phase = .loading }
        error = nil
        do {
            let response: DLCResponse = try await fetch(Self.dlcQuery, ["id": id])
            guard let dlc = response.dlc else {
                phase = .notFound
                return
            }
            // The default release comes from the viewer's runs, so wait for them
            if signedIn, let gameId = dlc.game?.id {
                await loadRuns(gameId: gameId)
            } else {
                runs = []
                runsFailed = false
            }
            guard !Task.isCancelled else { return }
            self.dlc = dlc
            if releaseId == nil || release == nil {
                releaseId = Runs.selectedRelease(
                    among: dlc.releases,
                    defaultIds: Runs.defaultReleaseIds(dlc.game?.editions ?? []),
                    picked: routeReleaseId,
                    runs: runs
                )?.id
            }
            phase = .loaded
        } catch {
            guard !Self.cancelled(error) else { return }
            if dlc == nil {
                phase = .failed(error.localizedDescription)
            } else {
                self.error = error.localizedDescription
            }
        }
    }

    /// Back from the Game screen, whose ticks may have started a run of this release
    func reloadRuns() async {
        guard signedIn, let gameId = dlc?.game?.id else { return }
        await loadRuns(gameId: gameId)
    }

    private func loadRuns(gameId: String) async {
        runLoads.begin()
        defer { runLoads.end() }
        do {
            let response: RunsResponse = try await fetch(Self.runsQuery, ["gameId": gameId])
            runs = response.myRuns ?? []
            runsFailed = false
        } catch {
            if !Task.isCancelled { runsFailed = true }
        }
    }

    /// Which of the selected release's lists gate its trophy, and the viewer's trophy for it.
    /// `again` reloads a release already loaded, for pull to refresh.
    func loadRelease(again: Bool = false) async {
        guard let id = releaseId, again || loadedFor != id || listsError != nil else { return }
        listsError = nil
        gatingIds = nil
        do {
            let response: ReleaseResponse = try await fetch(Self.releaseQuery, ["id": id])
            // The viewer picked another release meanwhile
            guard releaseId == id else { return }
            guard let release = response.release else {
                listsError = "This release isn’t in the catalog anymore."
                return
            }
            trophy = release.myTrophy
            gatingIds = Set((release.gatingAchievementSets ?? []).map(\.id))
            loadedFor = id
        } catch {
            if releaseId == id, !Self.cancelled(error) { listsError = error.localizedDescription }
        }
    }

    // MARK: - Writes

    /// Ticks or unticks an achievement in the selected run. The first tick on a
    /// release starts a PLAYING run on its own platform, through the one shared start.
    func toggle(_ achievementId: String) async {
        guard ticking, let release else { return }
        // What the viewer saw when they tapped
        let earned = self.run?.achievements?.contains { $0.achievement?.id == achievementId } != true
        // A reload on its way may bring a run another screen started: tick into
        // that one rather than start a second
        await runLoads.settled()
        guard ticking, releaseId == release.id else { return }
        var runId = self.run?.id
        if runId == nil { runId = await start(release)?.id }
        guard let runId, let result = await runTick.tick(achievementId: achievementId, earned: earned, runId: runId) else { return }
        save(result.run)
        // The viewer may have picked another release while the tick was in flight
        if releaseId == release.id { trophy = result.trophy }
    }

    private func start(_ release: Release) async -> Run? {
        guard let platformId = release.platform?.id,
              let run = await runTick.startRun(releaseId: release.id, platformId: platformId) else { return nil }
        save(run)
        pickedRunId = run.id
        return run
    }

    private func save(_ run: Run) {
        if let index = runs.firstIndex(where: { $0.id == run.id }) {
            runs[index] = run
        } else {
            runs.insert(run, at: 0)
        }
    }

    private func fetch<T: Decodable>(_ query: String, _ variables: [String: Any]) async throws -> T {
        try await NetworkService.shared.fetch(query: query, variables: variables)
    }

    /// The screen went away, or the account changed mid-request: nothing to report
    private static func cancelled(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    // MARK: - Documents

    private static let dlcQuery = """
    query DLCPage($id: ID!) {
        dlc(id: $id) {
            id
            name
            type
            description
            coverUrl
            game {
                id
                slug
                title
                coverUrl
                editions { id isDefault releases { id } }
            }
            releases {
                id
                coverUrl
                platform { id name slug }
                edition { id name }
                releaseDates { date region }
            }
            achievementSets {
                id
                title
                achievementCount
                game { id }
                releases { id }
                achievements { id title description iconUrl tier earnedPercent }
            }
        }
    }
    """

    private static let releaseQuery = """
    query DLCRelease($id: ID!) {
        release(id: $id) {
            id
            myTrophy { id earnedAt user { id } run { id } }
            gatingAchievementSets { id achievementCount game { id } }
        }
    }
    """

    private static let runsQuery = """
    query DLCRuns($gameId: ID!) {
        myRuns(gameId: $gameId) { \(Run.fields) }
    }
    """

    private struct DLCResponse: Decodable { let dlc: DLCPage? }
    private struct ReleaseResponse: Decodable { let release: Release? }
    private struct RunsResponse: Decodable { let myRuns: [Run]? }
}
