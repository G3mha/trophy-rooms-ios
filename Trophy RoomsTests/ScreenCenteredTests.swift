import CoreGraphics
import Testing
@testable import Trophy_Rooms

@MainActor
struct ScreenCenteredTests {
    private let window: CGFloat = 900

    @Test func movesTheContentToTheWindowsMiddle() {
        // Space from under a 100pt nav bar to the top of a 200pt bottom bar: its middle is 400, the window's 450
        let frame = CGRect(x: 0, y: 100, width: 400, height: 600)
        #expect(ScreenCentered.shift(frame: frame, contentHeight: 200, windowHeight: window) == 50)
    }

    @Test func staysInsideItsSpace() {
        // The space starts below the window's middle, so the content stops at its top edge
        let frame = CGRect(x: 0, y: 500, width: 400, height: 300)
        #expect(ScreenCentered.shift(frame: frame, contentHeight: 100, windowHeight: window) == -100)
    }

    @Test func leavesContentThatFillsItsSpaceAlone() {
        let frame = CGRect(x: 0, y: 100, width: 400, height: 200)
        #expect(ScreenCentered.shift(frame: frame, contentHeight: 200, windowHeight: window) == 0)
        #expect(ScreenCentered.shift(frame: frame, contentHeight: 0, windowHeight: window) == 0)
    }
}
