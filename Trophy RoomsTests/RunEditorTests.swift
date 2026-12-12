import Foundation
import Testing
@testable import Trophy_Rooms

// The run editor's draft: what picking a game, release or device does to the
// rest, and how a picked day goes to the server and comes back
@MainActor
struct RunEditorTests {
    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func release(_ id: String, on platformId: String) throws -> Release {
        try decode(#"{ "id": "\#(id)", "platform": { "id": "\#(platformId)", "name": "\#(platformId)" } }"#)
    }

    /// ps5 plays PS4 games backward compatible; the Steam Deck plays nothing officially
    private func devices() throws -> [RunDevice] {
        try decode(#"""
        [
            { "id": "ps4", "name": "PlayStation 4", "compatibleWith": [] },
            { "id": "ps5", "name": "PlayStation 5", "compatibleWith": [
                { "method": "BACKWARD_COMPATIBLE", "note": "Most PS4 games", "platform": { "id": "ps4" } }
            ] },
            { "id": "deck", "name": "Steam Deck", "compatibleWith": [] }
        ]
        """#)
    }

    // MARK: - Reset

    @Test func anotherReleaseStartsOverFromItsOwnPlatform() throws {
        var draft = RunDraft(release: try release("r-ps4", on: "ps4"))
        draft.pick(device: "deck", among: try devices())
        draft.method = .EMULATOR
        draft.copyId = "copy-of-ps4"
        draft.status = .PAUSED
        draft.notes = "Chapter 3"

        draft.pick(release: try release("r-ps5", on: "ps5"))

        #expect(draft.release?.id == "r-ps5")
        #expect(draft.deviceId == "ps5")
        #expect(draft.method == .NATIVE)
        #expect(draft.copyId == nil)
        // What the player said about the run itself stays
        #expect(draft.status == .PAUSED)
        #expect(draft.notes == "Chapter 3")
    }

    @Test func aPickedGameOpensOnItsFirstReleaseOutLikeTheGameScreen() throws {
        var draft = RunDraft(release: nil)
        let releases: [Release] = try decode(#"""
        [
            { "id": "remaster", "platform": { "id": "ps4", "name": "PS4" }, "releaseDates": [{ "date": "2015-01-01T00:00:00.000Z" }] },
            { "id": "original", "platform": { "id": "ps3", "name": "PS3" }, "releaseDates": [{ "date": "2011-01-01T00:00:00.000Z" }] }
        ]
        """#)
        draft.pick(game: releases)
        #expect(draft.release?.id == "original")
    }

    @Test func anotherGameStartsOverFromItsFirstRelease() throws {
        var draft = RunDraft(release: nil)
        #expect(draft.deviceId == nil)
        #expect(draft.method == nil)
        #expect(!draft.isComplete)

        draft.pick(game: [try release("zelda-switch", on: "switch"), try release("zelda-wiiu", on: "wiiu")])
        draft.pick(device: "deck", among: try devices())
        draft.copyId = "zelda-cart"

        draft.pick(game: [try release("mario-switch", on: "switch")])
        #expect(draft.release?.id == "mario-switch")
        #expect(draft.deviceId == "switch")
        #expect(draft.method == .NATIVE)
        #expect(draft.copyId == nil)

        // A game with no releases leaves nothing to save
        draft.pick(game: [])
        #expect(draft.release == nil)
        #expect(draft.deviceId == nil)
        #expect(draft.method == nil)
        #expect(!draft.isComplete)
    }

    // MARK: - Method

    @Test func nativeIsPreselectedOnlyOnTheReleasesOwnPlatform() throws {
        let devices = try devices()
        var draft = RunDraft(release: try release("r-ps4", on: "ps4"))
        #expect(draft.deviceId == "ps4")
        #expect(draft.method == .NATIVE)

        // A device that plays the release brings its own method
        draft.pick(device: "ps5", among: devices)
        #expect(draft.method == .BACKWARD_COMPATIBLE)

        // One that doesn't can still be picked: the method is left to the player
        draft.pick(device: "deck", among: devices)
        #expect(draft.deviceId == "deck")
        #expect(draft.method == nil)
        #expect(!draft.isComplete)
        draft.status = .BACKLOG
        #expect(draft.isComplete)

        draft.pick(device: "ps4", among: devices)
        #expect(draft.method == .NATIVE)

        draft.pick(device: nil, among: devices)
        #expect(draft.method == nil)
    }

    // MARK: - Dates

    @Test func aPickedDayIsSavedAtMidnightUTCAndReadBackAsThatDay() throws {
        // Late evening on the 3rd, where the device is: still the 3rd
        let picked = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 3, hour: 23, minute: 30)))
        var draft = RunDraft(release: try release("r1", on: "ps4"))
        draft.startedOn = picked
        #expect(draft.input["startedAt"] as? String == "2026-03-03T00:00:00.000Z")
        #expect(draft.input["finishedAt"] is NSNull)

        // A saved run's day comes back as that day, whatever the device's time zone
        let run: Run = try decode(#"{ "id": "run", "startedAt": "2026-03-03T00:00:00.000Z", "finishedAt": "2026-12-31T00:00:00.000Z" }"#)
        let saved = RunDraft(run: run)
        let started = try #require(saved.startedOn)
        let finished = try #require(saved.finishedOn)
        #expect(Calendar.current.dateComponents([.year, .month, .day], from: started) == DateComponents(year: 2026, month: 3, day: 3))
        #expect(Calendar.current.dateComponents([.year, .month, .day], from: finished) == DateComponents(year: 2026, month: 12, day: 31))
        #expect(saved.input["startedAt"] as? String == "2026-03-03T00:00:00.000Z")
        #expect(saved.input["finishedAt"] as? String == "2026-12-31T00:00:00.000Z")
    }

    @Test func emptyFieldsAreSentAsNullSoTheyClear() throws {
        let run: Run = try decode(#"{ "id": "run", "status": "BACKLOG", "notes": "  " }"#)
        let input = RunDraft(run: run).input
        #expect(input["status"] as? String == "BACKLOG")
        for field in ["deviceId", "method", "subscription", "copyId", "startedAt", "finishedAt", "notes"] {
            #expect(input[field] is NSNull, "\(field)")
        }
    }
}
