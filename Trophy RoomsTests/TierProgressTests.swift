import Testing
@testable import Trophy_Rooms

struct TierProgressTests {
    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    @Test func segmentsSplitByShare() {
        let segments = TierProgress.segments([
            .init(tier: .GOLD, earned: 2, total: 3),
            .init(tier: .SILVER, earned: 0, total: 7),
            .init(tier: .BRONZE, earned: 15, total: 30),
        ])
        #expect(segments.map(\.tier) == [.GOLD, .SILVER, .BRONZE])
        #expect(close(segments[0].share, 0.075))
        #expect(close(segments[1].share, 0.175))
        #expect(close(segments[2].share, 0.75))
        #expect(close(segments[0].fill, 2.0 / 3.0))
        #expect(close(segments[1].fill, 0))
        #expect(close(segments[2].fill, 0.5))
    }

    @Test func emptyTiersAreSkipped() {
        let segments = TierProgress.segments([
            .init(tier: .GOLD, earned: 0, total: 0),
            .init(tier: .BRONZE, earned: 4, total: 4),
        ])
        #expect(segments.count == 1)
        #expect(segments.first?.tier == .BRONZE)
        #expect(close(segments[0].share, 1))
        #expect(close(segments[0].fill, 1))
    }

    @Test func allEmptyGivesNoSegments() {
        let segments = TierProgress.segments([
            .init(tier: .GOLD, earned: 0, total: 0),
            .init(tier: .SILVER, earned: 0, total: 0),
            .init(tier: .BRONZE, earned: 0, total: 0),
        ])
        #expect(segments.isEmpty)
    }

    @Test func earnedIsClamped() {
        let segments = TierProgress.segments([.init(tier: .BRONZE, earned: 5, total: 2)])
        #expect(close(segments[0].fill, 1))
    }

    @Test func platinumIsDropped() {
        let segments = TierProgress.segments([
            .init(tier: .PLATINUM, earned: 1, total: 1),
            .init(tier: .GOLD, earned: 1, total: 2),
        ])
        #expect(segments.map(\.tier) == [.GOLD])
        #expect(close(segments[0].share, 1))
    }
}
