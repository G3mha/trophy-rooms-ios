import Foundation
import Testing
@testable import Trophy_Rooms

struct SteamSyncTests {
    @Test func batchesHoldTenIdsAtMost() {
        let ids = Array(1...25)
        #expect(SteamSyncAPI.batches(ids) == [Array(1...10), Array(11...20), Array(21...25)])
        #expect(SteamSyncAPI.batches([]).isEmpty)
        #expect(SteamSyncAPI.batches(Array(1...10)) == [Array(1...10)])
    }

    @Test func previewDecodesTheContract() throws {
        let json = """
        {"status":"READY","games":[{"appId":243470,"name":"Watch_Dogs","playtimeMinutes":2950,
        "lastPlayedAt":"2026-12-01T10:00:00.000Z","synced":false,"playedSinceSync":false,
        "release":{"id":"r1","coverUrl":null,"edition":{"game":{"coverUrl":"https://example.com/c.jpg"}}}}],
        "unmatched":[{"appId":999,"name":"FIFA 22"}]}
        """
        let preview = try JSONDecoder().decode(SteamSyncPreview.self, from: Data(json.utf8))
        #expect(preview.status == "READY")
        #expect(preview.games.first?.coverUrl == "https://example.com/c.jpg")
        #expect(preview.unmatched.map(\.appId) == [999])
    }

    @Test func resultDecodesARefusal() throws {
        let json = """
        {"success":false,"error":{"message":"Open Steam sync again to refresh your games","field":"appIds"},"games":[]}
        """
        let result = try JSONDecoder().decode(SteamSyncResult.self, from: Data(json.utf8))
        #expect(!result.success)
        #expect(result.error?.field == "appIds")
    }
}
