import Foundation
import Testing
@testable import Trophy_Rooms

// The DLC screen's picks: which of its releases opens, and which lists show on it
@MainActor
struct DLCTests {
    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func release(_ id: String, _ day: String?) -> String {
        let dates = day.map { #"[{ "date": "\#($0)T00:00:00.000Z", "region": "EUROPE" }]"# } ?? "[]"
        return #"{ "id": "\#(id)", "releaseDates": \#(dates) }"#
    }

    private func set(_ id: String, on releaseIds: String...) -> String {
        let releases = releaseIds.map { #"{ "id": "\#($0)" }"# }.joined(separator: ",")
        return #"{ "id": "\#(id)", "achievementCount": 1, "game": { "id": "g" }, "releases": [\#(releases)] }"#
    }

    @Test func theFirstReleaseOutOpensAmongTheDLCsReleases() throws {
        let releases: [Release] = try decode("[\(release("late", "2020-01-01")),\(release("early", "2018-01-01")),\(release("undated", nil))]")
        #expect(Runs.selectedRelease(among: releases, defaultIds: [], picked: nil, runs: [])?.id == "early")
    }

    @Test func aPickedReleaseOpensOnlyWhenTheDLCAppliesToIt() throws {
        let releases: [Release] = try decode("[\(release("a", "2018-01-01")),\(release("b", "2019-01-01"))]")
        #expect(Runs.selectedRelease(among: releases, defaultIds: [], picked: "b", runs: [])?.id == "b")
        #expect(Runs.selectedRelease(among: releases, defaultIds: [], picked: "elsewhere", runs: [])?.id == "a")
    }

    @Test func theViewersLastRunPicksTheReleaseWhenNothingIsPicked() throws {
        let releases: [Release] = try decode("[\(release("a", "2018-01-01")),\(release("b", "2019-01-01"))]")
        let runs: [Run] = try decode(#"[{ "id": "r1", "status": "PLAYING", "release": { "id": "b" } }]"#)
        #expect(Runs.selectedRelease(among: releases, defaultIds: [], picked: nil, runs: runs)?.id == "b")
    }

    @Test func aListShowsOnlyOnTheReleasesItIsLinkedTo() throws {
        let sets: [CatalogAchievementSet] = try decode("[\(set("one", on: "a", "b")),\(set("two", on: "b"))]")
        #expect(DLCLists.sets(sets, on: "a").map(\.id) == ["one"])
        #expect(DLCLists.sets(sets, on: "b").map(\.id) == ["one", "two"])
        #expect(DLCLists.sets(sets, on: nil).isEmpty)
    }

    @Test func aTickShowsOnlyWhenTheViewerIsTicking() throws {
        let sets: [CatalogAchievementSet] = try decode(#"[\#(set("one", on: "a"))]"#)
        let achievement: CatalogAchievement = try decode(#"{ "id": "x", "title": "T", "tier": "GOLD" }"#)
        #expect(DLCLists.row(achievement, in: sets[0], earned: ["x"], ticking: true).isCompleted == true)
        #expect(DLCLists.row(achievement, in: sets[0], earned: [], ticking: true).isCompleted == false)
        #expect(DLCLists.row(achievement, in: sets[0], earned: ["x"], ticking: false).isCompleted == nil)
    }
}
