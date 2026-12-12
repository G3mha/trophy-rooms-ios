import Foundation
import Testing
@testable import Trophy_Rooms

// Which runs the Trophy Room lists as in progress
@MainActor
struct TrophyRoomTests {
    private func runs(_ json: String) throws -> [Run] {
        try JSONDecoder().decode([Run].self, from: Data("[\(json)]".utf8))
    }

    private func run(_ id: String, _ status: String, ticked: Int, total: Int = 10) -> String {
        #"{ "id": "\#(id)", "status": "\#(status)", "progress": { "ticked": \#(ticked), "total": \#(total) } }"#
    }

    private func trophy(heldBy runId: String) throws -> Trophy {
        try JSONDecoder().decode(Trophy.self, from: Data(#"{ "id": "t", "user": { "id": "u" }, "run": { "id": "\#(runId)" } }"#.utf8))
    }

    @Test func onlyRunsUnderWayWithATickAreInProgress() throws {
        let all = try runs([
            run("playing", "PLAYING", ticked: 3),
            run("paused", "PAUSED", ticked: 1),
            run("fresh", "PLAYING", ticked: 0),
            run("backlog", "BACKLOG", ticked: 2),
            run("dropped", "DROPPED", ticked: 4),
        ].joined(separator: ","))
        #expect(TrophyRoomRows.inProgress(runs: all, trophies: []).map(\.id) == ["playing", "paused"])
    }

    @Test func theRunHoldingATrophyLeavesTheInProgressList() throws {
        let all = try runs([run("done", "COMPLETED", ticked: 10), run("again", "PLAYING", ticked: 2)].joined(separator: ","))
        #expect(TrophyRoomRows.inProgress(runs: all, trophies: [try trophy(heldBy: "done")]).map(\.id) == ["again"])
    }

    @Test func theFractionIsZeroWithoutATotalAndNeverPastOne() throws {
        let all = try runs([run("a", "PLAYING", ticked: 5), run("b", "PLAYING", ticked: 1, total: 0), run("c", "PLAYING", ticked: 12)].joined(separator: ","))
        #expect(TrophyRoomRows.fraction(all[0]) == 0.5)
        #expect(TrophyRoomRows.fraction(all[1]) == 0)
        #expect(TrophyRoomRows.fraction(all[2]) == 1)
    }
}
