import Foundation
import Testing
@testable import Trophy_Rooms

struct AdminTests {
    @Test func csvRowsKeyByHeaderWithAliases() throws {
        let csv = "Name,Desc,Tier,Icon\r\n\"Win, then win\",First win,gold,https://x/a.png\r\nSecond,,,\r\n"
        let rows = try AdminCSVImportSheet.rows(from: csv)
        #expect(rows.count == 2)
        #expect(rows[0]["title"] == "Win, then win")
        #expect(rows[0]["description"] == "First win")
        #expect(rows[0]["tier"] == "gold")
        #expect(rows[0]["iconurl"] == "https://x/a.png")
        #expect(rows[1]["title"] == "Second")
    }

    @Test func csvDoubledQuotesInsideQuotesAreOneQuote() throws {
        let rows = try AdminCSVImportSheet.rows(from: "title,description\n\"Say \"\"hi\"\"\",\"A \"\"quoted\"\", line\"\nB,Use the 3\" pipe\nC,third\n")
        #expect(rows.count == 3)
        #expect(rows[0]["title"] == "Say \"hi\"")
        #expect(rows[0]["description"] == "A \"quoted\", line")
        // A quote inside an unquoted field is text and doesn't swallow later rows
        #expect(rows[1]["description"] == "Use the 3\" pipe")
        #expect(rows[2]["title"] == "C")
    }

    @Test func csvUnclosedQuoteIsRefusedWithItsRow() {
        let error = #expect(throws: AdminAPI.Refused.self) {
            try AdminCSVImportSheet.rows(from: "title,description\nA,first\nB,\"never closed\nC,third\n")
        }
        #expect(error?.message == "Row 3 has an unclosed quote.")
    }

    @Test func csvWithoutATitleColumnIsRefused() {
        #expect(throws: AdminAPI.Refused.self) { try AdminCSVImportSheet.rows(from: "foo,bar\n1,2") }
    }

    @Test func catalogDatesKeepTheirUTCDay() throws {
        let date = try #require(AdminDate.date("2026-12-31T00:00:00.000Z"))
        #expect(AdminDate.iso(date) == "2026-12-31T00:00:00.000Z")
        #expect(AdminDate.date(nil) == nil)
    }

    @Test func moderationActionsFollowTheItemKind() {
        #expect(ModerationAction.allowed(for: .user) == [.dismiss, .clearName, .clearBio, .removeAvatar, .removeSocialLinks, .suspendOwner])
        #expect(ModerationAction.allowed(for: .product) == [.dismiss, .removeProductPhotos, .suspendOwner])
        #expect(ModerationAction.allowed(for: .list) == [.dismiss, .makeListPrivate, .suspendOwner])
    }

    @Test func moderationActionsSendTheApisNames() {
        #expect(ModerationAction.removeSocialLinks.rawValue == "REMOVE_SOCIAL_LINKS")
        #expect(ModerationAction.removeProductPhotos.rawValue == "REMOVE_PRODUCT_PHOTOS")
        #expect(ModerationAction.makeListPrivate.rawValue == "MAKE_LIST_PRIVATE")
    }
}
