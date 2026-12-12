import Foundation
import Testing
@testable import Trophy_Rooms

// The profile's numbers and in-progress runs
@MainActor
struct UserProfileTests {
    @Test func completionRateRunsZeroToOneHundred() {
        #expect(UserProfileViewModel.completionText(0) == "0%")
        #expect(UserProfileViewModel.completionText(42.4) == "42%")
        #expect(UserProfileViewModel.completionText(99.5) == "100%")
        #expect(UserProfileViewModel.completionText(100) == "100%")
    }

    @Test func aProfileListsPlayingAndPausedRunsOnly() throws {
        let json = ["PLAYING", "PAUSED", "COMPLETED", "DROPPED", "BACKLOG"]
            .enumerated().map { #"{ "id": "r\#($0.offset)", "status": "\#($0.element)", "createdAt": "2026-01-0\#(9 - $0.offset)" }"# }
            .joined(separator: ",")
        let runs = try JSONDecoder().decode([Run].self, from: Data("[\(json)]".utf8))
        #expect(UserProfileViewModel.inProgress(runs).map(\.id) == ["r0", "r1"])
    }

    @Test func playingAndPausedMergeNewestFirst() throws {
        let runs = try JSONDecoder().decode([Run].self, from: Data(#"""
        [{ "id": "playing-old", "status": "PLAYING", "createdAt": "2026-01-01T00:00:00.000Z" },
         { "id": "paused-new", "status": "PAUSED", "createdAt": "2026-03-01T00:00:00.000Z" }]
        """#.utf8))
        #expect(UserProfileViewModel.inProgress(runs).map(\.id) == ["paused-new", "playing-old"])
    }

    @Test func aNewPlayerDecodesWithNoRunsAndZeroCounts() throws {
        let json = #"""
        { "user": { "id": "u", "name": null, "createdAt": null, "achievementCount": 0, "trophyCount": 0, "gamesPlayedCount": 0,
          "bio": null, "avatarUrl": null, "socialLinks": [], "allTime": [], "platinums": [], "collection": [],
          "stats": { "goldCount": 0, "silverCount": 0, "bronzeCount": 0, "completionRate": 0 } },
          "playing": [], "paused": [] }
        """#
        let response = try JSONDecoder().decode(UserProfileQueryResponse.self, from: Data(json.utf8))
        #expect(response.user?.gamesPlayedCount == 0)
        #expect(response.playing.isEmpty && response.paused.isEmpty)
    }
}

// The profile editor's candidates, which follow the server's eligibility rules
@MainActor
struct ShowcaseCandidateTests {
    private func game(_ id: String) -> String {
        #"{ "id": "\#(id)", "slug": "\#(id)-slug", "title": "Game \#(id)", "coverUrl": null }"#
    }

    private func release(_ gameId: String) -> String {
        #"{ "id": "rel-\#(gameId)", "edition": { "id": "e", "game": \#(game(gameId)) } }"#
    }

    @Test func platinumsAreTheGamesOfTheViewersTrophiesOnceEach() throws {
        let json = ["a", "b", "a"].enumerated().map {
            #"{ "id": "t\#($0.offset)", "user": { "id": "u" }, "release": \#(release($0.element)) }"#
        }.joined(separator: ",")
        let trophies = try JSONDecoder().decode([Trophy].self, from: Data("[\(json)]".utf8))
        #expect(ShowcaseCandidates.platinums(trophies: trophies).map(\.id) == ["a", "b"])
    }

    @Test func collectionGamesAreThoseOfEveryReleaseOfEveryCopiedProduct() throws {
        let json = #"[{ "id": "c1", "product": { "id": "p1", "releases": [\#(release("a")), \#(release("b"))] } }, { "id": "c2", "product": { "id": "p2", "releases": [\#(release("b"))] } }, { "id": "c3" }]"#
        let copies = try JSONDecoder().decode([Copy].self, from: Data(json.utf8))
        let games = ShowcaseCandidates.collection(copies: copies)
        #expect(games.map(\.id) == ["a", "b"])
        #expect(games.first?.slug == "a-slug")
    }

    @Test func aViewerWithNothingHasNoCandidates() {
        #expect(ShowcaseCandidates.platinums(trophies: []).isEmpty)
        #expect(ShowcaseCandidates.collection(copies: []).isEmpty)
    }
}
