import Foundation
import Testing
@testable import Trophy_Rooms

@MainActor
struct RunTickTests {
    private static func response(_ json: String) throws -> RunMutationResponse {
        try JSONDecoder().decode(RunMutationResponse.self, from: Data(json.utf8))
    }

    private static let started = """
    { "createRun": { "success": true, "error": null,
      "run": { "id": "run1", "status": "PLAYING", "release": { "id": "r1" }, "achievements": [] } } }
    """

    @Test func aStartWhileOneIsOnItsWayGetsTheSameRun() async throws {
        var calls = 0
        var hold = true
        var gate: CheckedContinuation<Void, Never>?
        let runTick = RunTick { _, _ in
            calls += 1
            if hold { await withCheckedContinuation { gate = $0 } }
            return try Self.response(Self.started)
        }

        let first = Task { await runTick.startRun(releaseId: "r1", platformId: "p1") }
        let second = Task { await runTick.startRun(releaseId: "r1", platformId: "p1") }
        // Both calls are in before the server answers the first
        while gate == nil { await Task.yield() }
        hold = false
        gate?.resume()
        let runs = [await first.value, await second.value]

        #expect(calls == 1)
        #expect(runs.map { $0?.id } == ["run1", "run1"])
        // Once that start has landed, the next one is a new run
        _ = await runTick.startRun(releaseId: "r1", platformId: "p1")
        #expect(calls == 2)
    }

    @Test func aTickKeepsTheServersRunAndTrophy() async throws {
        var sent: [String: Any] = [:]
        let runTick = RunTick { _, variables in
            sent = variables
            return try Self.response("""
            { "setRunAchievement": { "success": true, "error": null,
              "run": { "id": "run1", "progress": { "ticked": 1, "total": 1 },
                       "achievements": [{ "id": "ra1", "earnedAt": "2026-12-11T09:00:00.000Z", "achievement": { "id": "a1" } }] },
              "trophy": { "id": "t1", "earnedAt": "2026-12-11T09:00:00.000Z", "user": { "id": "u1" }, "run": { "id": "run1" } } } }
            """)
        }

        let result = await runTick.tick(achievementId: "a1", earned: true, runId: "run1")

        #expect(sent["runId"] as? String == "run1")
        #expect(sent["earned"] as? Bool == true)
        #expect(result?.run.achievements?.first?.earnedAt == "2026-12-11T09:00:00.000Z")
        #expect(result?.run.progress?.ticked == 1)
        #expect(result?.trophy?.id == "t1")
        #expect(runTick.pending.isEmpty)
        #expect(runTick.error == nil)
    }

    private static let ticked = """
    { "setRunAchievement": { "success": true, "error": null, "trophy": null,
      "run": { "id": "run1", "achievements": [{ "id": "ra1", "earnedAt": "2026-12-11T09:00:00.000Z", "achievement": { "id": "a1" } }] } } }
    """

    @Test func aSecondTickOnTheSameAchievementWhileOneIsOnItsWayIsRefused() async throws {
        var calls = 0
        var gate: CheckedContinuation<Void, Never>?
        let runTick = RunTick { _, _ in
            calls += 1
            await withCheckedContinuation { gate = $0 }
            return try Self.response(Self.ticked)
        }

        let first = Task { await runTick.tick(achievementId: "a1", earned: true, runId: "run1") }
        while gate == nil { await Task.yield() }
        let second = await runTick.tick(achievementId: "a1", earned: false, runId: "run1")

        #expect(second == nil)
        #expect(calls == 1)
        #expect(runTick.pending == ["a1"])
        #expect(runTick.error == nil)
        gate?.resume()
        #expect(await first.value?.run.id == "run1")
        #expect(runTick.pending.isEmpty)
    }

    @Test func aWriteThatSucceedsClearsTheLastError() async throws {
        var calls = 0
        let runTick = RunTick { _, _ in
            calls += 1
            if calls == 1 { throw URLError(.notConnectedToInternet) }
            return try Self.response(Self.ticked)
        }

        _ = await runTick.tick(achievementId: "a1", earned: true, runId: "run1")
        #expect(runTick.error != nil)
        _ = await runTick.tick(achievementId: "a1", earned: true, runId: "run1")
        #expect(runTick.error == nil)
    }

    @Test func aRefusedTickReportsTheServersReason() async throws {
        let runTick = RunTick { _, _ in
            try Self.response("""
            { "setRunAchievement": { "success": false, "run": null, "trophy": null,
              "error": { "code": "FORBIDDEN", "message": "That run isn't yours.", "field": null } } }
            """)
        }

        let result = await runTick.tick(achievementId: "a1", earned: true, runId: "run1")

        #expect(result == nil)
        #expect(runTick.error == "That run isn't yours.")
        #expect(runTick.pending.isEmpty)
    }

    @Test func aFirstTickWaitsForEveryRunsReloadOnItsWay() async {
        let loads = RunLoads()
        await loads.settled() // nothing on its way: returns at once

        loads.begin()
        loads.begin()
        var settled = false
        let waiter = Task { @MainActor in
            await loads.settled()
            settled = true
        }
        await Task.yield()
        loads.end()
        await Task.yield()
        #expect(!settled)
        loads.end()
        await waiter.value
        #expect(settled)
    }
}
