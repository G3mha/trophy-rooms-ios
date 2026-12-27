import Foundation
import Observation

/// The product screen's data. Anyone gets the product; a signed-in viewer also
/// gets their copies of it, whether it's on their buylist, and whether they can edit it.
@Observable
final class ProductViewModel {
    enum Phase {
        case loading, loaded, notFound
        case failed(String)
    }

    let productId: String
    private(set) var phase = Phase.loading
    private(set) var product: Product?
    private(set) var signedIn = false
    /// The viewer's copies of the product; nil until loaded, or when the load failed
    private(set) var copies: [Copy]?
    /// The viewer's buylist items for the product; nil until loaded, or when the load failed
    private var buylistItemIds: [String]?
    private var viewer: Viewer?
    /// A buylist write on its way
    private(set) var isWriting = false
    /// The last refused or failed write
    var error: String?

    init(productId: String) {
        self.productId = productId
    }

    /// The API lets the product's creator and trusted users edit it
    var canEdit: Bool {
        guard let viewer, let product else { return false }
        return viewer.role == .TRUSTED || viewer.role == .ADMIN || product.createdBy?.id == viewer.id
    }

    /// Nil when the buylist didn't load, so the screen can't offer to add or remove
    var isOnBuylist: Bool? { buylistItemIds.map { !$0.isEmpty } }

    func load(signedIn: Bool) async {
        self.signedIn = signedIn
        guard signedIn else {
            await loadProduct()
            return
        }
        async let mine: Void = loadMine()
        await loadProduct()
        await mine
    }

    private func loadProduct() async {
        if product == nil { phase = .loading }
        error = nil
        do {
            let response: ProductResponse = try await NetworkService.shared.fetch(query: Self.productQuery, variables: ["id": productId])
            guard let product = response.product else {
                phase = .notFound
                return
            }
            self.product = product
            phase = .loaded
        } catch {
            guard !isCancellation(error) else { return }
            if product == nil {
                phase = .failed(error.localizedDescription)
            } else {
                self.error = error.localizedDescription
            }
        }
    }

    private func loadMine() async {
        guard let response: MineResponse = try? await NetworkService.shared.fetch(query: Self.mineQuery) else { return }
        viewer = response.me
        copies = (response.myCollection ?? []).filter { $0.product?.id == productId }
        buylistItemIds = (response.myBuylist ?? []).filter { $0.product?.id == productId }.map(\.id)
    }

    // MARK: - Writes

    func addToBuylist() async {
        await write {
            let result = try await sendWrite(CollectionMutations.addToBuylist, ["input": ["productId": productId]], \.addToBuylist, or: "Couldn’t add it to your buylist.")
            if let item = result.item { buylistItemIds?.append(item.id) }
        }
    }

    func removeFromBuylist() async {
        guard let itemId = buylistItemIds?.first else { return }
        await write {
            _ = try await sendWrite(CollectionMutations.removeFromBuylist, ["id": itemId], \.removeFromBuylist, or: "Couldn’t remove it from your buylist.")
            buylistItemIds?.removeAll { $0 == itemId }
        }
    }

    /// The add-a-copy flow added, saved or removed one of the viewer's copies
    func apply(_ outcome: AddCopyFlow.Outcome) async {
        switch outcome {
        case .added(let copy):
            copies?.append(copy)
        case .saved(let copy):
            if let index = copies?.firstIndex(where: { $0.id == copy.id }) { copies?[index] = copy }
        case .removed(let copyId):
            copies?.removeAll { $0.id == copyId }
        case .changed:
            await loadMine()
        }
    }

    private func write(_ body: () async throws -> Void) async {
        guard !isWriting else { return }
        isWriting = true
        error = nil
        defer { isWriting = false }
        do {
            try await body()
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
        }
    }

    // MARK: - Documents

    private static let productQuery = """
    query ProductPage($id: ID!) {
        product(id: $id) {
            id
            name
            format
            region
            variant
            barcode
            serial
            releaseDate
            mediaCount
            contents
            frontImageUrl
            backImageUrl
            platform { id name slug }
            createdBy { id }
            releases {
                id
                coverUrl
                platform { id name slug }
                edition { id name game { id slug title coverUrl dlcs { id name } } }
            }
            includedDlcs { id name coverUrl }
        }
    }
    """

    private static let mineQuery = """
    query ProductViewer {
        me { id role }
        myCollection { \(Copy.fields) }
        myBuylist(filter: { kind: PRODUCT }) { id product { id } }
    }
    """

    private struct Viewer: Decodable {
        let id: String
        let role: UserRole?
    }

    private struct ProductResponse: Decodable { let product: Product? }

    /// A buylist item as this screen needs it: which product it is
    private struct BuylistEntry: Decodable {
        struct Ref: Decodable { let id: String }
        let id: String
        let product: Ref?
    }

    private struct MineResponse: Decodable {
        let me: Viewer?
        let myCollection: [Copy]?
        let myBuylist: [BuylistEntry]?
    }
}
