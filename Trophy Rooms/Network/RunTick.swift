import Foundation
import Observation

/// Ticks achievements on a run and starts runs. Each write waits for the
/// server, so earnedAt, progress and the trophy are always the server's. A
/// refused or failed write sets `error` and returns nil, so the caller keeps
/// the state the server last gave it. Replaces TrophyTick.
@Observable
final class RunTick {
    typealias Send = (_ query: String, _ variables: [String: Any]) async throws -> RunMutationResponse

    /// Achievements with a tick on its way to the server
    private(set) var pending: Set<String> = []
    /// The last refused or failed write, for the screen to show. A write that succeeds clears it.
    var error: String?

    @ObservationIgnored private let send: Send
    @ObservationIgnored private var starting: [String: Task<Run?, Never>] = [:]

    init(send: @escaping Send = { try await NetworkService.shared.fetch(query: $0, variables: $1) }) {
        self.send = send
    }

    /// Ticks or unticks an achievement on a run. Returns the run as the server
    /// has it after the tick, and the trophy for its release after it (nil for
    /// none), or nil when the tick failed. While a tick on the achievement is on
    /// its way, another is refused (nil, nothing changes), so the two can't land
    /// out of order.
    func tick(achievementId: String, earned: Bool, runId: String) async -> (run: Run, trophy: Trophy?)? {
        guard !pending.contains(achievementId) else { return nil }
        pending.insert(achievementId)
        defer { pending.remove(achievementId) }
        let variables: [String: Any] = ["runId": runId, "achievementId": achievementId, "earned": earned]
        guard let result = await write(Self.setRunAchievement, variables, \.setRunAchievement, or: "Couldn’t update the trophy."),
              let run = result.run else { return nil }
        return (run, result.trophy)
    }

    /// Starts a run of a release on its own platform, played natively, unless
    /// `fields` (the run editor's createRun input) say otherwise. One start per
    /// release at a time: a call while one is on its way gets the same run,
    /// without its own status or fields. Returns nil when the start failed.
    ///
    /// The guard lives on this RunTick and clears once the start lands, so a
    /// screen shares one instance for all its starts, and saves the returned run
    /// before it ticks again: a start after that is a new run.
    func startRun(releaseId: String, platformId: String?, status: RunStatus = .PLAYING, fields: [String: Any] = [:]) async -> Run? {
        if let inFlight = starting[releaseId] { return await inFlight.value }
        var input: [String: Any] = [
            "releaseId": releaseId, "deviceId": platformId ?? NSNull(),
            "method": PlayMethod.NATIVE.rawValue, "status": status.rawValue,
        ]
        input.merge(fields) { _, picked in picked }
        let start = Task { await write(Self.createRun, ["input": input], \.createRun, or: "Couldn’t start a run.")?.run }
        starting[releaseId] = start
        defer { starting[releaseId] = nil }
        return await start.value
    }

    private func write(
        _ document: String,
        _ variables: [String: Any],
        _ field: KeyPath<RunMutationResponse, RunMutationResult?>,
        or fallback: String
    ) async -> RunMutationResult? {
        do {
            let result = try await send(document, variables)[keyPath: field]
            if result?.success == true, result?.run != nil {
                error = nil
                return result
            }
            error = result?.error?.message ?? fallback
        } catch is CancellationError {
            // The account changed mid-write: nothing to report to the new one
        } catch {
            self.error = error.localizedDescription
        }
        return nil
    }

    private static let setRunAchievement = """
    mutation SetRunAchievement($runId: ID!, $achievementId: ID!, $earned: Boolean!) {
        setRunAchievement(runId: $runId, achievementId: $achievementId, earned: $earned) {
            success
            error { code message field }
            run { \(Run.fields) }
            trophy { id earnedAt user { id } release { id } run { id completedAt } }
        }
    }
    """

    private static let createRun = """
    mutation CreateRun($input: CreateRunInput!) {
        createRun(input: $input) {
            success
            error { code message field }
            run { \(Run.fields) }
        }
    }
    """
}

struct RunMutationResponse: Decodable {
    let createRun: RunMutationResult?
    let setRunAchievement: RunMutationResult?
}

/// Reloads of a screen's runs that are on their way. A first tick waits for
/// them, so it starts a run only once the runs say there's none to tick into:
/// a run another screen started can't be missed, and the tap isn't dropped.
final class RunLoads {
    private var count = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func begin() { count += 1 }

    func end() {
        count -= 1
        guard count == 0 else { return }
        let ready = waiters
        waiters = []
        ready.forEach { $0.resume() }
    }

    /// Returns once no reload is on its way
    func settled() async {
        while count > 0 {
            await withCheckedContinuation { waiters.append($0) }
        }
    }
}
