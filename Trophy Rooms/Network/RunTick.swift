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
    /// The last refused or failed write, for the screen to show and clear
    var error: String?

    @ObservationIgnored private let send: Send
    @ObservationIgnored private var starting: [String: Task<Run?, Never>] = [:]

    init(send: @escaping Send = { try await NetworkService.shared.fetch(query: $0, variables: $1) }) {
        self.send = send
    }

    /// Ticks or unticks an achievement on a run. Returns the run as the server
    /// has it after the tick, and the trophy for its release after it (nil for
    /// none), or nil when the tick failed.
    func tick(achievementId: String, earned: Bool, runId: String) async -> (run: Run, trophy: Trophy?)? {
        pending.insert(achievementId)
        defer { pending.remove(achievementId) }
        let variables: [String: Any] = ["runId": runId, "achievementId": achievementId, "earned": earned]
        guard let result = await write(Self.setRunAchievement, variables, \.setRunAchievement, or: "Couldn't update the trophy."),
              let run = result.run else { return nil }
        return (run, result.trophy)
    }

    /// Starts a run of a release on its own platform, played natively. One
    /// start per release at a time: a call while one is on its way gets the
    /// same run. Returns nil when the start failed.
    func startRun(releaseId: String, platformId: String, status: RunStatus = .PLAYING) async -> Run? {
        if let inFlight = starting[releaseId] { return await inFlight.value }
        let input: [String: Any] = [
            "releaseId": releaseId, "deviceId": platformId,
            "method": PlayMethod.NATIVE.rawValue, "status": status.rawValue,
        ]
        let start = Task { await write(Self.createRun, ["input": input], \.createRun, or: "Couldn't start a run.")?.run }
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
            if result?.success == true, result?.run != nil { return result }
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
