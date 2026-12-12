import Foundation

// The collection's writes: copies, products, the buylist and the sell list.
// One response type holds every mutation's field, so each document decodes
// into it and the caller reads the field it asked for.

/// createProduct, updateProduct and setProductImage answer with the product's id
struct CatalogWrite: Decodable, WriteResult {
    let success: Bool?
    let error: MutationError?
    let id: String?
}

struct CopyWrite: Decodable, WriteResult {
    let success: Bool?
    let error: MutationError?
    let copy: Copy?
}

struct BuylistItemWrite: Decodable, WriteResult {
    struct Item: Decodable { let id: String }
    let success: Bool?
    let error: MutationError?
    let item: Item?
}

struct SellListWrite: Decodable, WriteResult {
    struct Item: Decodable { let id: String }
    let success: Bool?
    let error: MutationError?
    let item: Item?
}

struct CollectionWrites: Decodable {
    var addCopy: CopyWrite?
    var updateCopy: CopyWrite?
    var removeCopy: CopyWrite?
    var createProduct: CatalogWrite?
    var updateProduct: CatalogWrite?
    var setProductImage: CatalogWrite?
    var addToBuylist: BuylistItemWrite?
    var removeFromBuylist: BuylistItemWrite?
    var addToSellList: SellListWrite?
    var updateSellListItem: SellListWrite?
    var removeFromSellList: SellListWrite?
    var markAsSold: SellListWrite?
}

/// The server refused a write, or answered without a result
struct WriteFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Sends one mutation and returns its result when the server took it. Throws
/// the server's message, or `fallback` when it gave none.
func sendWrite<Result: WriteResult>(
    _ document: String,
    _ variables: [String: Any],
    _ field: KeyPath<CollectionWrites, Result?>,
    or fallback: String
) async throws -> Result {
    let response: CollectionWrites = try await NetworkService.shared.fetch(query: document, variables: variables)
    return try checked(response[keyPath: field], or: fallback)
}

/// The result when the server took the write; otherwise the failure to throw
func checked<Result: WriteResult>(_ result: Result?, or fallback: String) throws -> Result {
    guard let result, result.success == true else {
        throw WriteFailure(message: result?.error?.message ?? fallback)
    }
    return result
}

/// The screen went away, or the account changed mid-request: nothing to report
func isCancellation(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled
}

/// The documents for those writes; each asks only for what its screens read back
enum CollectionMutations {
    static let addCopy = """
    mutation AddCopy($input: AddCopyInput!) {
        addCopy(input: $input) {
            success
            error { code message field }
            copy { \(Copy.fields) }
        }
    }
    """

    static let updateCopy = """
    mutation UpdateCopy($id: ID!, $input: UpdateCopyInput!) {
        updateCopy(id: $id, input: $input) {
            success
            error { code message field }
            copy { \(Copy.fields) }
        }
    }
    """

    static let removeCopy = """
    mutation RemoveCopy($id: ID!) {
        removeCopy(id: $id) {
            success
            error { code message field }
        }
    }
    """

    static let createProduct = """
    mutation CreateProduct($input: CreateProductInput!) {
        createProduct(input: $input) {
            success
            id
            error { code message field }
        }
    }
    """

    static let updateProduct = """
    mutation UpdateProduct($id: ID!, $input: UpdateProductInput!) {
        updateProduct(id: $id, input: $input) {
            success
            id
            error { code message field }
        }
    }
    """

    static let setProductImage = """
    mutation SetProductImage($productId: ID!, $side: ProductImageSide!, $path: String) {
        setProductImage(productId: $productId, side: $side, path: $path) {
            success
            id
            error { code message field }
        }
    }
    """

    static let addToBuylist = """
    mutation AddToBuylist($input: AddToBuylistInput!) {
        addToBuylist(input: $input) {
            success
            error { code message field }
            item { id }
        }
    }
    """

    static let removeFromBuylist = """
    mutation RemoveFromBuylist($id: ID!) {
        removeFromBuylist(id: $id) {
            success
            error { code message field }
        }
    }
    """

    static let addToSellList = """
    mutation AddToSellList($input: AddToSellListInput!) {
        addToSellList(input: $input) {
            success
            error { code message field }
            item { id }
        }
    }
    """

    static let updateSellListItem = """
    mutation UpdateSellListItem($id: ID!, $input: UpdateSellListItemInput!) {
        updateSellListItem(id: $id, input: $input) {
            success
            error { code message field }
            item { id }
        }
    }
    """

    static let removeFromSellList = """
    mutation RemoveFromSellList($id: ID!) {
        removeFromSellList(id: $id) {
            success
            error { code message field }
        }
    }
    """

    static let markAsSold = """
    mutation MarkAsSold($id: ID!, $input: MarkAsSoldInput!) {
        markAsSold(id: $id, input: $input) {
            success
            error { code message field }
        }
    }
    """
}
