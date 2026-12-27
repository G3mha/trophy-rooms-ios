import Foundation
import Observation

/// What the Trophy Room lists, from the viewer's runs and trophies
enum TrophyRoomRows {
    /// Runs under way with something ticked: not backlog or dropped, and not the
    /// run that holds its release's trophy, which the platinum list shows
    static func inProgress(runs: [Run], trophies: [Trophy]) -> [Run] {
        let holders = Set(trophies.compactMap { $0.run?.id })
        return runs.filter { run in
            run.status != .BACKLOG && run.status != .DROPPED
                && (run.progress?.ticked ?? 0) > 0
                && !holders.contains(run.id)
        }
    }

    /// 0 to 1; 0 when the release has no trophies to tick
    static func fraction(_ run: Run) -> Double {
        guard let ticked = run.progress?.ticked, let total = run.progress?.total, total > 0 else { return 0 }
        return min(Double(ticked) / Double(total), 1)
    }
}

/// The signed-in viewer's Trophy Room: their totals, trophies and runs under way
@Observable
final class TrophyRoomViewModel {
    enum Phase {
        case loading, loaded
        case failed(String)
    }

    struct Totals: Decodable {
        let trophyCount: Int
        let achievementCount: Int
        let gamesPlayedCount: Int
    }

    private(set) var phase = Phase.loading
    private(set) var totals: Totals?
    private(set) var trophies: [Trophy] = []
    private(set) var runs: [Run] = []
    /// A pull to refresh that failed, for the screen to show
    var refreshError: String?

    var inProgress: [Run] { TrophyRoomRows.inProgress(runs: runs, trophies: trophies) }

    /// `reportsFailure`: the viewer asked for it, so a failure over loaded data says so
    func load(reportsFailure: Bool = false) async {
        if totals == nil { phase = .loading }
        refreshError = nil
        do {
            async let me: MeResponse = NetworkService.shared.fetch(query: Self.meQuery)
            async let myRuns: RunsResponse = NetworkService.shared.fetch(query: Self.runsQuery)
            async let myTrophies = TrophyFeed.mine()
            let (meResponse, runsResponse, trophyList) = try await (me, myRuns, myTrophies)
            totals = meResponse.me
            runs = runsResponse.myRuns ?? []
            trophies = trophyList
            phase = .loaded
        } catch {
            guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
            if totals == nil {
                phase = .failed(error.localizedDescription)
            } else if reportsFailure {
                refreshError = "Couldn’t refresh. \(error.localizedDescription)"
            }
        }
    }

    private static let meQuery = """
    query TrophyRoomTotals {
        me { id trophyCount achievementCount gamesPlayedCount }
    }
    """

    private static let runsQuery = """
    query TrophyRoomRuns {
        myRuns { \(Run.fields) }
    }
    """

    private struct MeResponse: Decodable { let me: Totals? }
    private struct RunsResponse: Decodable { let myRuns: [Run]? }
}
