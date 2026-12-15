import AVFoundation
import Foundation
import Testing
import UIKit
@testable import Trophy_Rooms

// The add-a-copy flow: its steps, the guard that keeps a product from being
// added twice, the photo rules, and what happens without a camera
@MainActor
struct AddCopyTests {
    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func product(_ id: String) throws -> Product {
        try decode(#"{ "id": "\#(id)", "name": "Super Mario Odyssey", "format": "CARTRIDGE" }"#)
    }

    private func release() throws -> Release {
        try decode(#"""
        {
            "id": "r1",
            "platform": { "id": "switch", "name": "Nintendo Switch" },
            "edition": { "id": "e1", "name": "Standard", "game": {
                "id": "g1", "title": "Super Mario Odyssey", "dlcs": [{ "id": "d1", "name": "Costume pack" }]
            } }
        }
        """#)
    }

    /// Everything createProduct needs
    private func completeDraft() throws -> ProductDraft {
        var draft = ProductDraft(release: try release(), barcode: "045496590420")
        draft.format = .CARTRIDGE
        draft.region = .NORTH_AMERICA
        return draft
    }

    /// Counts the writes a form sends, and answers each as the server would
    private final class FakeServer {
        var sent: [String] = []
        var uploads: [String] = []
        var failUploads = false

        func send(_ document: String, _ variables: [String: Any]) async throws -> CollectionWrites {
            let field = ["createProduct", "updateProduct", "setProductImage"].first { document.contains("\($0)(") } ?? "?"
            sent.append(field)
            // Long enough for a second tap to arrive while the first is out
            try await Task.sleep(for: .milliseconds(20))
            let json = #"{ "\#(field)": { "success": true, "id": "p1" } }"#
            return try JSONDecoder().decode(CollectionWrites.self, from: Data(json.utf8))
        }

        func upload(_ path: String, _ jpeg: Data) async throws {
            uploads.append(path)
            if failUploads { throw URLError(.notConnectedToInternet) }
        }
    }

    private func form(_ server: FakeServer) throws -> ProductFormModel {
        ProductFormModel(draft: try completeDraft(), send: server.send, upload: server.upload)
    }

    // MARK: - Steps

    @Test func aFoundProductGoesToItsCopyAndBackToTheSearch() throws {
        var steps = AddCopySteps(product: nil)
        #expect(steps.step == .find)
        #expect(!steps.canGoBack)

        steps.pick(try product("p1"))
        #expect(steps.step == .details)
        #expect(steps.product?.id == "p1")

        steps.back()
        #expect(steps.step == .find)
    }

    @Test func backFromANewProductsCopyReturnsToItsForm() throws {
        var steps = AddCopySteps(product: nil)
        steps.createProduct()
        #expect(steps.step == .create)

        steps.added(try product("p1"))
        #expect(steps.step == .details)
        #expect(steps.addedProductId == "p1")

        // The form edits the product it added; it doesn't start a second one
        steps.back()
        #expect(steps.step == .create)
        steps.back()
        #expect(steps.step == .find)

        // A product found afterwards goes back to the search
        steps.pick(try product("p2"))
        steps.back()
        #expect(steps.step == .find)
    }

    @Test func startedOnAProductOrCopyThereIsNoSearch() throws {
        var steps = AddCopySteps(product: try product("p1"))
        #expect(steps.step == .details)
        #expect(!steps.canGoBack)
        steps.back()
        steps.createProduct()
        #expect(steps.step == .details)
    }

    // MARK: - Duplicate guard

    @Test func aDoubleTapAddsOneProduct() async throws {
        let server = FakeServer()
        let model = try form(server)

        let first = Task { await model.save() }
        let second = Task { await model.save() }
        let saved = [await first.value, await second.value]

        #expect(saved.filter { $0 }.count == 1)
        #expect(server.sent == ["createProduct"])
        #expect(model.productId == "p1")
    }

    @Test func savingAgainAfterGoingBackEditsTheSameProduct() async throws {
        let server = FakeServer()
        let model = try form(server)

        #expect(await model.save())
        model.draft.variant = "Nintendo Selects"
        #expect(await model.save())

        #expect(server.sent == ["createProduct", "updateProduct"])
        #expect(!model.isNew)
    }

    @Test func anIncompleteFormSendsNothing() async throws {
        let server = FakeServer()
        var draft = try completeDraft()
        draft.releases = []
        let model = ProductFormModel(draft: draft, send: server.send, upload: server.upload)

        #expect(await model.save() == false)
        #expect(server.sent.isEmpty)
    }

    // MARK: - Photos

    @Test func photosUploadOneSideAtATimeIntoTheProductsFolder() async throws {
        let server = FakeServer()
        let model = try form(server)
        model.photos = [.FRONT: Data([1]), .BACK: Data([2])]

        #expect(await model.save())

        #expect(server.sent == ["createProduct", "setProductImage", "setProductImage"])
        #expect(server.uploads.count == 2)
        #expect(server.uploads[0].hasPrefix("p1/front-") && server.uploads[0].hasSuffix(".jpg"))
        #expect(server.uploads[1].hasPrefix("p1/back-"))
        #expect(!model.photosFailed)
        #expect(model.photos.isEmpty)
    }

    @Test func aPhotoThatDoesntUploadStillAddsTheProduct() async throws {
        let server = FakeServer()
        server.failUploads = true
        let model = try form(server)
        model.photos = [.FRONT: Data([1])]

        #expect(await model.save())

        #expect(model.productId == "p1")
        #expect(model.photosFailed)
        // Not set on the product, and kept for another try
        #expect(server.sent == ["createProduct"])
        #expect(model.photos[.FRONT] != nil)
    }

    @Test func photosAreJPEGsUnderFiveMegabytes() throws {
        #expect(ProductPhoto.fits(5_242_880))
        #expect(!ProductPhoto.fits(5_242_881))

        // A big PNG shrinks to 1600 points on its longest side and comes out a JPEG
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: format).pngData { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
        }
        let jpeg = try ProductPhoto.jpeg(from: png)

        #expect(jpeg.starts(with: [0xFF, 0xD8, 0xFF]))
        #expect(ProductPhoto.fits(jpeg.count))
        let shrunk = try #require(UIImage(data: jpeg))
        #expect(shrunk.size == CGSize(width: 1600, height: 1200))
    }

    @Test func somethingThatIsntAnImageIsRefused() {
        #expect(throws: ProductPhoto.Problem.self) {
            try ProductPhoto.jpeg(from: Data("not an image".utf8))
        }
    }

    @Test func aPhotoGoesInItsProductsFolder() throws {
        let id = try #require(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"))
        #expect(ProductPhoto.path(productId: "p1", side: .BACK, id: id) == "p1/back-e621e1f8-c36c-495a-93fc-0c247a3e6e5f.jpg")
    }

    // MARK: - No camera

    @Test func aRefusedCameraFallsBackToTyping() {
        let denied = BarcodeScanAccess.of(supported: true, available: false, camera: .denied)
        #expect(denied == .denied)
        #expect(!denied.canScan)
        #expect(denied.message?.contains("type the barcode") == true)

        #expect(BarcodeScanAccess.of(supported: true, available: false, camera: .restricted) == .denied)
        #expect(BarcodeScanAccess.of(supported: false, available: false, camera: .authorized) == .unavailable)
        #expect(BarcodeScanAccess.of(supported: true, available: false, camera: .authorized) == .unavailable)
        #expect(BarcodeScanAccess.of(supported: false, available: false, camera: .authorized).message != nil)
    }

    @Test func aCameraNobodyAskedForStillOffersTheScanner() {
        let access = BarcodeScanAccess.of(supported: true, available: false, camera: .notDetermined)
        #expect(access == .askFirst)
        #expect(access.canScan)
        #expect(BarcodeScanAccess.of(supported: true, available: true, camera: .authorized) == .ready)
    }

    @Test func aScannedUPCIsLookedUpAsPrintedFirst() {
        // The scanner reads a UPC-A as an EAN-13 with a leading zero
        #expect(Barcode.candidates("0045496590420") == ["045496590420", "0045496590420"])
        #expect(Barcode.candidates("045496590420") == ["045496590420", "0045496590420"])
        #expect(Barcode.candidates("4 902370-535716") == ["4902370535716"])
        // Anything but digits, spaces and dashes is kept as typed, as the server does
        #expect(Barcode.candidates(" HAC-P-AAACA ") == ["HAC-P-AAACA"])
        #expect(Barcode.candidates("  ").isEmpty)
    }

    // MARK: - Drafts

    @Test func aNewProductStartsFromItsRelease() throws {
        var draft = ProductDraft(release: try release(), barcode: "045496590420")
        #expect(draft.name == "Super Mario Odyssey")
        #expect(draft.platformId == "switch")
        #expect(draft.releases.map(\.id) == ["r1"])
        #expect(draft.barcode == "045496590420")
        #expect(!draft.isComplete)

        draft.format = .CARTRIDGE
        draft.region = .EUROPE
        draft.dlcIds = ["d1", "from-another-game"]
        #expect(draft.isComplete)
        let input = draft.input
        #expect(input["includedDlcIds"] as? [String] == ["d1"])
        #expect(input["variant"] is NSNull)
    }

    @Test func aDigitalCopyHasNoParts() {
        var draft = CopyDraft()
        draft.hasBox = true
        draft.isSealed = true
        let input = draft.input(physical: false)
        #expect(input["hasDisc"] as? Bool == false)
        #expect(input["hasBox"] as? Bool == false)
        #expect(input["isSealed"] as? Bool == false)
        #expect(input["purchasePrice"] is NSNull)
        #expect(draft.input(physical: true)["hasBox"] as? Bool == true)
    }

    @Test func aCopyReadsAsCollectorsWriteIt() throws {
        let complete: Copy = try decode(#"""
        { "id": "c1", "hasDisc": true, "hasBox": true, "hasManual": true, "condition": "NEAR_MINT",
          "product": { "id": "p1", "format": "CARTRIDGE" } }
        """#)
        #expect(complete.completeness.text == "CIB")
        #expect(complete.spokenSummary == "CIB, Near mint")
        #expect(complete.isComplete)

        let sealed: Copy = try decode(#"{ "id": "c2", "isSealed": true, "hasDisc": true, "product": { "id": "p1" } }"#)
        #expect(sealed.completeness.text == "Sealed")

        // A game with no box is loose: its medium's icon, and only what came with it in words
        let loose: Copy = try decode(#"""
        { "id": "c3", "hasDisc": true, "hasManual": true, "hasExtras": true, "product": { "id": "p1", "format": "CARTRIDGE" } }
        """#)
        #expect(loose.completeness.loose)
        #expect(loose.completeness.text == "+ manual + extras")
        #expect(loose.spokenSummary == "Loose cartridge + manual + extras")

        let boxed: Copy = try decode(#"{ "id": "c4", "hasDisc": true, "hasBox": true, "product": { "id": "p1" } }"#)
        #expect(boxed.completeness.text == "Boxed")
        let boxOnly: Copy = try decode(#"{ "id": "c5", "hasBox": true, "product": { "id": "p1" } }"#)
        #expect(boxOnly.completeness.text == "Box only")
    }

    @Test func aRegionReadsAsItsCode() {
        #expect(Region.NORTH_AMERICA.code == "NTSC-U")
        #expect(Region.JAPAN.code == "NTSC-J")
        #expect(Region.EUROPE.code == "PAL")
        #expect(Region.EUROPE.optionLabel == "Europe (PAL)")
        #expect(Region.WORLDWIDE.optionLabel == "Worldwide (region free)")
    }

    @Test func aTypedPriceTakesACommaAndRefusesWords() {
        #expect(TypedPrice("24,99").value == 24.99)
        #expect(TypedPrice("").isValid && TypedPrice("").value == nil)
        #expect(!TypedPrice("cheap").isValid)
        #expect(!TypedPrice("-5").isValid)
        #expect(TypedPrice.text(25) == "25")
        #expect(TypedPrice.text(24.5) == "24.50")
        // Past Int.max a whole price still reads back, without trapping
        #expect(TypedPrice.text(Double(Int.max)) == "9223372036854775808.00")
        #expect(TypedPrice(TypedPrice.text(1e19)).value == 1e19)
    }
}
