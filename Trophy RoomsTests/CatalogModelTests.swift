import Foundation
import Testing
@testable import Trophy_Rooms

// One fixture per model, shaped like the catalog API's answers
@MainActor
struct CatalogModelTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test func game() throws {
        let game = try decode(CatalogGame.self, """
        {
          "id": "g1", "slug": "metroid-dread", "title": "Metroid Dread", "description": "Samus on ZDR.",
          "coverUrl": "https://assets.example/dread.jpg", "developer": "MercurySteam", "publisher": "Nintendo",
          "genre": "Action", "firstReleaseDate": "2021-10-08T00:00:00.000Z", "type": "BASE_GAME",
          "achievementCount": 27, "trophyCount": 3,
          "editions": [{ "id": "e1", "name": "Standard", "isDefault": true, "releases": [{ "id": "r1" }] }],
          "releases": [{ "id": "r1", "platform": { "id": "p1", "name": "Nintendo Switch", "slug": "switch" } }],
          "achievementSets": [{ "id": "s1", "achievementCount": 27, "game": { "id": "g1" } }],
          "dlcs": [{ "id": "d1", "name": "Boss Rush", "coverUrl": null }],
          "relations": [{ "id": "rel1", "kind": "BASED_ON", "fromGame": { "id": "g1" }, "toGame": { "id": "g0", "slug": "metroid-fusion" } }]
        }
        """)
        #expect(game.slug == "metroid-dread")
        #expect(game.type == .BASE_GAME)
        #expect(game.achievementCount == 27)
        #expect(game.trophyCount == 3)
        #expect(game.editions?.first?.releases?.first?.id == "r1")
        #expect(game.releases?.first?.platform?.slug == "switch")
        #expect(game.relations?.first?.kind == .BASED_ON)
        #expect(game.relations?.first?.toGame?.slug == "metroid-fusion")
    }

    @Test func edition() throws {
        let edition = try decode(Edition.self, """
        {
          "id": "e1", "name": "Deluxe", "slug": "deluxe", "description": null, "isDefault": false,
          "game": { "id": "g1", "slug": "mario-odyssey", "title": "Super Mario Odyssey" },
          "includedDlcs": [{ "id": "d1", "name": "Costume Pack", "type": "DLC" }],
          "releases": [{ "id": "r1" }, { "id": "r2" }]
        }
        """)
        #expect(edition.isDefault == false)
        #expect(edition.game?.slug == "mario-odyssey")
        #expect(edition.includedDlcs?.first?.type == .DLC)
        #expect(edition.releases?.map(\.id) == ["r1", "r2"])
    }

    @Test func release() throws {
        let release = try decode(Release.self, """
        {
          "id": "r1", "coverUrl": "https://assets.example/r1.jpg", "description": null,
          "platform": { "id": "p1", "name": "PlayStation 4", "slug": "ps4" },
          "edition": { "id": "e1", "name": "Standard", "game": { "id": "g1", "slug": "watch-dogs" } },
          "releaseDates": [{ "date": "2014-05-27T00:00:00.000Z", "region": "NORTH_AMERICA" }],
          "achievementSets": [{ "id": "s1", "title": "Trophies", "type": "OFFICIAL", "visibility": "PUBLIC",
                                "achievementCount": 50, "game": { "id": "g1" } }],
          "gatingAchievementSets": [{ "id": "s1", "achievementCount": 50, "game": { "id": "g1" } }],
          "myTrophy": { "id": "t1", "earnedAt": "2026-12-01T20:15:00.000Z", "user": { "id": "u1" }, "run": { "id": "run1" } }
        }
        """)
        #expect(release.platform?.name == "PlayStation 4")
        #expect(release.edition?.game?.slug == "watch-dogs")
        #expect(release.releaseDates?.first?.region == .NORTH_AMERICA)
        #expect(release.achievementSets?.first?.type == .OFFICIAL)
        #expect(release.gatingAchievementSets?.map(\.id) == ["s1"])
        #expect(release.myTrophy?.earnedAt == "2026-12-01T20:15:00.000Z")
        #expect(release.myTrophy?.run?.id == "run1")
    }

    @Test func releaseDate() throws {
        let date = try decode(ReleaseDate.self, #"{ "date": "2017-10-27T00:00:00.000Z", "region": "JAPAN" }"#)
        #expect(date.date == "2017-10-27T00:00:00.000Z")
        #expect(date.region == .JAPAN)
    }

    @Test func product() throws {
        let product = try decode(Product.self, """
        {
          "id": "pr1", "name": "Super Mario Odyssey", "format": "CARTRIDGE", "region": "EUROPE", "variant": "First print",
          "barcode": "045496420901", "serial": "HAC-P-AADHA", "storefront": null, "contents": ["Cartridge", "Case"],
          "mediaCount": 1, "releaseDate": "2017-10-27T00:00:00.000Z",
          "frontImageUrl": "https://assets.example/front.jpg", "backImageUrl": null,
          "platform": { "id": "p1", "name": "Nintendo Switch", "slug": "switch" },
          "releases": [{ "id": "r1" }], "includedDlcs": [], "createdBy": { "id": "u1", "name": "Sam" }
        }
        """)
        #expect(product.format == .CARTRIDGE)
        #expect(product.region == .EUROPE)
        #expect(product.contents == ["Cartridge", "Case"])
        #expect(product.includedDlcs?.isEmpty == true)
        #expect(product.createdBy?.name == "Sam")
    }

    @Test func copy() throws {
        let copy = try decode(Copy.self, """
        {
          "id": "c1", "condition": "NEAR_MINT", "hasBox": true, "hasDisc": false, "hasExtras": false, "hasManual": true,
          "isSealed": false, "notes": "Small scuff", "purchasePrice": 39.99, "purchasedAt": "2026-11-02T00:00:00.000Z",
          "createdAt": "2026-11-02T10:00:00.000Z", "updatedAt": "2026-11-03T10:00:00.000Z",
          "product": { "id": "pr1", "name": "Super Mario Odyssey", "format": "CARTRIDGE" }
        }
        """)
        #expect(copy.condition == .NEAR_MINT)
        #expect(copy.purchasePrice == 39.99)
        #expect(copy.product?.format == .CARTRIDGE)
    }

    @Test func run() throws {
        let run = try decode(Run.self, """
        {
          "id": "run1", "status": "COMPLETED", "startedAt": "2026-11-01T00:00:00.000Z", "finishedAt": "2026-11-20T00:00:00.000Z",
          "completedAt": "2026-11-20T21:00:00.000Z", "createdAt": "2026-11-01T09:00:00.000Z", "updatedAt": "2026-11-20T21:00:00.000Z",
          "method": "BACKWARD_COMPATIBLE", "subscription": "PLAYSTATION_PLUS", "notes": null,
          "device": { "id": "p5", "name": "PlayStation 5", "slug": "ps5" }, "copy": { "id": "c1" },
          "progress": { "ticked": 50, "total": 50 },
          "release": { "id": "r1", "platform": { "id": "p4", "name": "PlayStation 4", "slug": "ps4" } },
          "achievements": [{ "id": "ra1", "earnedAt": "2026-11-20T21:00:00.000Z", "achievement": { "id": "a1" } }]
        }
        """)
        #expect(run.status == .COMPLETED)
        #expect(run.method == .BACKWARD_COMPATIBLE)
        #expect(run.subscription == .PLAYSTATION_PLUS)
        #expect(run.device?.slug == "ps5")
        #expect(run.progress?.ticked == 50)
        #expect(run.achievements?.first?.achievement?.id == "a1")
    }

    @Test func someoneElsesRunLeavesTheOwnersFieldsNil() throws {
        let run = try decode(Run.self, """
        { "id": "run2", "status": "PLAYING", "method": null, "subscription": null, "notes": null,
          "device": null, "copy": null, "updatedAt": null }
        """)
        #expect(run.status == .PLAYING)
        #expect(run.device == nil)
        #expect(run.updatedAt == nil)
    }

    @Test func runAchievement() throws {
        let tick = try decode(RunAchievement.self, """
        { "id": "ra1", "earnedAt": "2026-12-10T18:30:12.000Z", "achievement": { "id": "a1", "title": "Ninja", "tier": "GOLD" } }
        """)
        #expect(tick.earnedAt == "2026-12-10T18:30:12.000Z")
        #expect(tick.achievement?.tier == .GOLD)
    }

    @Test func trophy() throws {
        let trophy = try decode(Trophy.self, """
        {
          "id": "t1", "earnedAt": "2026-12-01T20:15:00.000Z",
          "user": { "id": "u1", "name": "Sam", "avatarUrl": null },
          "release": { "id": "r1", "coverUrl": "https://assets.example/r1.jpg" },
          "run": { "id": "run1", "completedAt": "2026-12-01T20:15:00.000Z" }
        }
        """)
        #expect(trophy.user.name == "Sam")
        #expect(trophy.release?.id == "r1")
        #expect(trophy.run?.completedAt == "2026-12-01T20:15:00.000Z")
    }

    @Test func publicUser() throws {
        let user = try decode(CatalogPublicUser.self, #"{ "id": "u1", "name": "Sam", "avatarUrl": "https://assets.example/a.jpg" }"#)
        #expect(user.name == "Sam")
        #expect(user.avatarUrl == "https://assets.example/a.jpg")
    }

    @Test func dlc() throws {
        let dlc = try decode(CatalogDLC.self, """
        {
          "id": "d1", "name": "Bloodline", "slug": "bloodline", "type": "EXPANSION", "description": "Aiden and Wrench.",
          "coverUrl": "https://assets.example/d1.jpg", "game": { "id": "g2", "slug": "watch-dogs-2", "title": "Watch Dogs 2" }
        }
        """)
        #expect(dlc.type == .EXPANSION)
        #expect(dlc.game?.slug == "watch-dogs-2")
    }

    @Test func achievementSet() throws {
        let set = try decode(CatalogAchievementSet.self, """
        {
          "id": "s1", "title": "Trophies", "type": "OFFICIAL", "visibility": "PUBLIC", "countsTowardTrophy": true,
          "achievementCount": 2, "game": { "id": "g1", "slug": "metroid-dread" },
          "dlc": null, "releases": [{ "id": "r1" }],
          "achievements": [
            { "id": "a1", "title": "Full Clear", "description": "Get 100% of items", "iconUrl": null, "tier": "GOLD", "earnedPercent": 12.5 },
            { "id": "a2", "title": "First Steps", "description": null, "iconUrl": null, "tier": "BRONZE", "earnedPercent": null }
          ]
        }
        """)
        #expect(set.visibility == .PUBLIC)
        #expect(set.achievementCount == 2)
        #expect(set.game.slug == "metroid-dread")
        #expect(set.achievements?.map(\.tier) == [.GOLD, .BRONZE])
        #expect(set.achievements?.first?.earnedPercent == 12.5)
        #expect(set.achievements?.last?.earnedPercent == nil)
    }

    // A field the schema marks non-null, or an enum value the app doesn't know,
    // fails the decode instead of turning into nil
    @Test func missingNonNullFieldsAndUnknownValuesFail() {
        #expect(throws: DecodingError.self) {
            try decode(CatalogGame.self, #"{ "id": "g1", "achievementCount": 3 }"#)
        }
        #expect(throws: DecodingError.self) {
            try decode(CatalogAchievementSet.self, #"{ "id": "s1", "achievementCount": 3 }"#)
        }
        #expect(throws: DecodingError.self) {
            try decode(Trophy.self, #"{ "id": "t1", "earnedAt": "2026-12-01T20:15:00.000Z" }"#)
        }
        #expect(throws: DecodingError.self) {
            try decode(Run.self, #"{ "id": "run1", "status": "FINISHED" }"#)
        }
    }
}
