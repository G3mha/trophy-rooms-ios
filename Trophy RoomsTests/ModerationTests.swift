import Foundation
import Testing
@testable import Trophy_Rooms

struct ModerationTests {
    @Test func reasonsReadAsTheyDoOnTheWeb() {
        #expect(ReportReason.allCases.map(\.label) == ["Spam", "Offensive", "Wrong info", "Something else"])
    }

    @Test func detailsAreTrimmedAndEmptyMeansNone() {
        #expect(ReportDraft(details: "  hi  ").trimmedDetails == "hi")
        #expect(ReportDraft(details: "   ").trimmedDetails == nil)
    }

    @Test func detailsOver500CharactersAreTooLong() {
        #expect(ReportDraft(details: String(repeating: "a", count: 501)).isTooLong)
        #expect(!ReportDraft(details: String(repeating: "a", count: 500)).isTooLong)
        // Spaces around the text don't count toward the limit
        #expect(!ReportDraft(details: " " + String(repeating: "a", count: 500) + " ").isTooLong)
    }
}
