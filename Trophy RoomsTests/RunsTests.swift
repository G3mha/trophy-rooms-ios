import Foundation
import Testing
@testable import Trophy_Rooms

// The Game screen's picks: which release opens, which run ticks go to, how
// runs are numbered, and which run holds the trophy
@MainActor
struct RunsTests {
    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    /// A release out on a day, or never dated
    private func release(_ id: String, _ day: String?) -> String {
        let dates = day.map { #"[{ "date": "\#($0)T00:00:00.000Z", "region": "EUROPE" }]"# } ?? "[]"
        return #"{ "id": "\#(id)", "releaseDates": \#(dates) }"#
    }

    private func edition(_ id: String, isDefault: Bool, _ releases: String...) -> String {
        #"{ "id": "\#(id)", "isDefault": \#(isDefault), "releases": [\#(releases.joined(separator: ","))] }"#
    }

    private func editions(_ editions: String...) throws -> [Edition] {
        try decode("[\(editions.joined(separator: ","))]")
    }

    private func runs(_ runs: String...) throws -> [Run] {
        try decode("[\(runs.joined(separator: ","))]")
    }

    private func run(_ id: String, on releaseId: String, _ status: String = "PLAYING", started: String? = nil) -> String {
        let startedAt = started.map { #""\#($0)T00:00:00.000Z""# } ?? "null"
        return #"{ "id": "\#(id)", "status": "\#(status)", "startedAt": \#(startedAt), "release": { "id": "\#(releaseId)" } }"#
    }

    // MARK: - The default release

    @Test func theEarliestReleaseOpensAndUndatedOnesGoLast() throws {
        let game = try editions(
            edition("e1", isDefault: false, release("undated", nil), release("later", "2018-01-01")),
            edition("e2", isDefault: true, release("first", "2017-03-03"))
        )
        #expect(Runs.firstReleased(game)?.id == "first")

        let undatedFirst = try editions(edition("e1", isDefault: true, release("undated", nil), release("dated", "2020-05-01")))
        #expect(Runs.firstReleased(undatedFirst)?.id == "dated")
    }

    @Test func releasesOutTheSameDayGoToTheDefaultEdition() throws {
        let defaultSecond = try editions(
            edition("deluxe", isDefault: false, release("deluxe-switch", "2017-03-03")),
            edition("standard", isDefault: true, release("standard-switch", "2017-03-03"))
        )
        #expect(Runs.firstReleased(defaultSecond)?.id == "standard-switch")

        let defaultFirst = try editions(
            edition("standard", isDefault: true, release("standard-switch", "2017-03-03")),
            edition("deluxe", isDefault: false, release("deluxe-switch", "2017-03-03"))
        )
        #expect(Runs.firstReleased(defaultFirst)?.id == "standard-switch")

        // With no default Edition the first listed wins
        let noDefault = try editions(
            edition("a", isDefault: false, release("a-switch", "2017-03-03")),
            edition("b", isDefault: false, release("b-switch", "2017-03-03"))
        )
        #expect(Runs.firstReleased(noDefault)?.id == "a-switch")
    }

    @Test func theRoutesReleaseWinsWhenItIsTheGames() throws {
        let game = try editions(edition("e1", isDefault: true, release("r1", "2017-03-03"), release("r2", "2019-01-01")))
        let played = try runs(run("run1", on: "r1"))

        #expect(Runs.selectedRelease(game, picked: "r2", runs: played)?.id == "r2")
        // Another game's release falls through to the runs
        #expect(Runs.selectedRelease(game, picked: "elsewhere", runs: played)?.id == "r1")
    }

    @Test func theLastPlayedReleaseThatIsntDroppedOpensNext() throws {
        let game = try editions(edition("e1", isDefault: true, release("r1", "2017-03-03"), release("r2", "2019-01-01")))

        // Most recently updated first, as myRuns gives them: the dropped run is skipped
        let played = try runs(run("dropped", on: "r1", "DROPPED"), run("paused", on: "r2", "PAUSED"))
        #expect(Runs.selectedRelease(game, picked: nil, runs: played)?.id == "r2")

        // Every run dropped, or only runs of releases the game doesn't have: the first one out
        let dropped = try runs(run("dropped", on: "r2", "DROPPED"), run("other", on: "another-game"))
        #expect(Runs.selectedRelease(game, picked: nil, runs: dropped)?.id == "r1")
    }

    // MARK: - Runs

    @Test func aReleasesRunsAreNumberedByStartDateThenId() throws {
        let all = try runs(
            run("a", on: "r1"),
            run("m", on: "r1", started: "2026-03-01"),
            run("z", on: "r1", started: "2026-01-01"),
            run("b", on: "r1", started: "2026-01-01"),
            run("other", on: "r2", started: "2025-01-01")
        )

        let ordered = Runs.of(all, releaseId: "r1")

        // Same day: by id. Never started: last.
        #expect(ordered.map(\.id) == ["b", "z", "m", "a"])
        #expect(ordered.map { Runs.label($0, among: ordered) } == ["Run 1", "Run 2", "Run 3", "Run 4"])
        #expect(Runs.of(all, releaseId: nil).isEmpty)
    }

    @Test func ticksGoToThePickedRunElseTheLastPlayedOneThatIsntDropped() throws {
        // Most recently updated first
        let all = try runs(
            run("dropped", on: "r1", "DROPPED"),
            run("replay", on: "r1", "PLAYING"),
            run("first", on: "r1", "COMPLETED"),
            run("elsewhere", on: "r2")
        )

        #expect(Runs.selected(all, releaseId: "r1", picked: [nil, nil])?.id == "replay")
        // The switcher's pick wins over the route's run
        #expect(Runs.selected(all, releaseId: "r1", picked: ["first", "replay"])?.id == "first")
        #expect(Runs.selected(all, releaseId: "r1", picked: [nil, "dropped"])?.id == "dropped")
        // A run of another release isn't this release's
        #expect(Runs.selected(all, releaseId: "r1", picked: ["elsewhere", nil])?.id == "replay")
        #expect(Runs.selected(all, releaseId: "r3", picked: [nil, nil]) == nil)
    }

    @Test func aReplayNeverShowsTheFirstRunsTrophyAsItsOwn() throws {
        let trophy: Trophy = try decode(#"{ "id": "t1", "earnedAt": "2026-02-01T10:00:00.000Z", "user": { "id": "u1" }, "run": { "id": "first" } }"#)
        let both = try runs(run("replay", on: "r1"), run("first", on: "r1", "COMPLETED"))

        #expect(Runs.holdsTrophy(both[1], trophy))
        #expect(!Runs.holdsTrophy(both[0], trophy))
        #expect(!Runs.holdsTrophy(nil, trophy))
        #expect(!Runs.holdsTrophy(both[1], nil))
    }

    // MARK: - Where a run is played

    @Test func playedOnSaysOnlyWhatTheReleaseDoesnt() throws {
        func played(device: String?, method: String?) throws -> Run {
            let device = device.map { #"{ "id": "\#($0)", "name": "\#($0 == "ps2" ? "PlayStation 2" : "PlayStation 3")" }"# } ?? "null"
            let method = method.map { #""\#($0)""# } ?? "null"
            return try decode(#"{ "id": "run", "device": \#(device), "method": \#(method), "release": { "id": "r1", "platform": { "id": "ps2", "name": "PlayStation 2" } } }"#)
        }

        // The release's own platform, played natively, goes without saying
        #expect(Runs.playedOn(try played(device: "ps2", method: "NATIVE")) == nil)
        #expect(Runs.playedOn(try played(device: nil, method: nil)) == nil)
        #expect(Runs.playedOn(try played(device: "ps3", method: "BACKWARD_COMPATIBLE")) == "on PlayStation 3, backward compatible")
        #expect(Runs.playedOn(try played(device: "ps2", method: "EMULATOR")) == "on PlayStation 2, emulator")
        // A planned run on another device may not say how yet
        #expect(Runs.playedOn(try played(device: "ps3", method: nil)) == "on PlayStation 3")
    }
}
