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
            .enumerated().map { #"{ "id": "r\#($0.offset)", "status": "\#($0.element)" }"# }
            .joined(separator: ",")
        let runs = try JSONDecoder().decode([Run].self, from: Data("[\(json)]".utf8))
        #expect(UserProfileViewModel.inProgress(runs).map(\.id) == ["r0", "r1"])
    }

    @Test func aNewPlayerDecodesWithNoRunsAndZeroCounts() throws {
        let json = #"""
        { "user": { "id": "u", "name": null, "createdAt": null, "achievementCount": 0, "trophyCount": 0, "gamesPlayedCount": 0,
          "bio": null, "avatarUrl": null, "socialLinks": [], "allTime": [], "platinums": [], "collection": [],
          "stats": { "goldCount": 0, "silverCount": 0, "bronzeCount": 0, "completionRate": 0 } },
          "userRuns": [] }
        """#
        let response = try JSONDecoder().decode(UserProfileQueryResponse.self, from: Data(json.utf8))
        #expect(response.user?.gamesPlayedCount == 0)
        #expect(response.userRuns.isEmpty)
    }
}
