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

    @Test func csvWithoutATitleColumnIsRefused() {
        #expect(throws: AdminAPI.Refused.self) { try AdminCSVImportSheet.rows(from: "foo,bar\n1,2") }
    }

    @Test func catalogDatesKeepTheirUTCDay() throws {
        let date = try #require(AdminDate.date("2026-12-31T00:00:00.000Z"))
        #expect(AdminDate.iso(date) == "2026-12-31T00:00:00.000Z")
        #expect(AdminDate.date(nil) == nil)
    }
}
