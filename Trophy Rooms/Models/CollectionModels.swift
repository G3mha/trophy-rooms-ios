import Foundation

// The viewer's collection on the catalog API: copies, buylist items and sell
// list items, and how the screens read them. The same rules as
// CatalogModels.swift: ids are non-optional, everything else optional.

extension Product {
    /// A product as the collection, the buylist, product search and the
    /// add-a-copy flow show it: embed in a Product selection
    static let cardFields = """
    id
    name
    format
    region
    variant
    barcode
    frontImageUrl
    platform { id name slug }
    releases {
        id
        coverUrl
        platform { id name slug }
        edition { id name game { id slug title coverUrl } }
    }
    """

    /// The box photo, else the art of the first release it holds
    var coverUrl: String? {
        frontImageUrl ?? releases?.first?.coverUrl ?? releases?.first?.edition?.game?.coverUrl
    }

    /// What a copy's hasDisc stands for: the disc, cartridge, card or code that holds the game
    var mediumLabel: String {
        switch format {
        case .CARTRIDGE: return "Cartridge"
        case .CARD: return "Game card"
        case .DOWNLOAD_CODE: return "Code"
        default: return "Disc"
        }
    }

    /// The SF Symbol for what holds the game, shown alone for a loose copy
    var mediumSymbol: String {
        switch format {
        case .CARTRIDGE, .CARD: return "sdcard"
        case .DOWNLOAD_CODE: return "ticket"
        default: return "opticaldisc"
        }
    }

    /// "Nintendo Switch · PAL · Nintendo Selects"
    var fullLine: String {
        [platform?.name, line].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension Copy {
    /// A copy with its product, as the collection shows it: embed in a Copy selection
    static let fields = """
    id
    condition
    hasBox
    hasDisc
    hasExtras
    hasManual
    isSealed
    notes
    purchasePrice
    purchasedAt
    createdAt
    product { \(Product.cardFields) }
    """

    var isComplete: Bool { hasDisc == true && hasBox == true && hasManual == true }

    /// How complete the copy is, as collectors say it, the same as the web's `completeness`:
    /// "Sealed", "CIB", "Boxed", "Box only" and so on, with "+ extras" after. A game with no box is
    /// loose, which shows as its medium's icon (`loose`), so its text is only what came with it,
    /// like "+ manual". `spoken` says it all for VoiceOver.
    var completeness: (loose: Bool, text: String, spoken: String) {
        if product?.format == .DIGITAL { return (false, "Digital", "Digital") }
        if isSealed == true { return (false, "Sealed", "Sealed") }
        let (game, box, manual) = (hasDisc == true, hasBox == true, hasManual == true)
        let loose = game && !box
        let base = loose ? (manual ? "+ manual" : "")
            : game ? (manual ? "CIB" : "Boxed")
            : box ? (manual ? "Box and manual" : "Box only")
            : manual ? "Manual only" : ""
        let text = hasExtras == true ? (base.isEmpty ? "+ extras" : "\(base) + extras") : base
        let medium = (product?.mediumLabel ?? "Disc").lowercased()
        let spoken = loose ? ["Loose \(medium)", text].filter { !$0.isEmpty }.joined(separator: " ") : text
        return (loose, text, spoken)
    }

    /// The copy for VoiceOver: "Loose cartridge, Good", "CIB, Near mint"
    var spokenSummary: String {
        [completeness.spoken, condition?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension ItemCondition {
    /// "Near mint", in sentence case
    var label: String { displayName.prefix(1) + displayName.dropFirst().lowercased() }
}

/// "$12.50"
func dollars(_ value: Double) -> String {
    String(format: "$%.2f", value)
}

// MARK: - Buylist

enum BuylistKind: String, Codable, CaseIterable {
    case RELEASE
    case PRODUCT

    var label: String { self == .RELEASE ? "Games" : "Products" }
}

/// Something the viewer wants: a release, which any product holding it
/// answers, or one exact product. Exactly one of the two is set.
struct BuylistItem: Codable, Identifiable {
    let id: String
    let priority: BuylistPriority?
    let notes: String?
    let targetPrice: Double?
    let addedAt: String?
    let release: Release?
    let product: Product?

    static let fields = """
    id
    priority
    notes
    targetPrice
    addedAt
    release {
        id
        coverUrl
        platform { id name slug }
        edition { id name game { id slug title coverUrl } }
    }
    product { \(Product.cardFields) }
    """

    var kind: BuylistKind { product == nil ? .RELEASE : .PRODUCT }
    var title: String { product?.name ?? release?.edition?.game?.title ?? "" }
    var coverUrl: String? { product?.coverUrl ?? release?.coverUrl ?? release?.edition?.game?.coverUrl }
    var platform: Platform? { product?.platform ?? release?.platform }

    /// "Nintendo Switch · Standard" for a release, "Cartridge · Europe" for a product
    var line: String {
        if let product { return product.line }
        return [release?.platform?.name, release?.edition?.name].compactMap { $0 }.joined(separator: " · ")
    }

    /// The product, or the game on the release
    var route: Route? {
        if let product { return .product(id: product.id) }
        guard let slug = release?.edition?.game?.slug else { return nil }
        return .game(slug: slug, releaseId: release?.id)
    }
}

struct BuylistStats: Codable {
    let totalItems: Int?
    let totalTargetCost: Double?
    let highPriorityCount: Int?
    let mediumPriorityCount: Int?
    let lowPriorityCount: Int?
    let releaseCount: Int?
    let productCount: Int?
}

// MARK: - Sell list

/// A copy the viewer is selling or sold. Its condition is the copy's.
struct SellListItem: Codable, Identifiable {
    let id: String
    let price: Double?
    let listingUrl: String?
    let notes: String?
    let status: SellListItemStatus?
    let salePrice: Double?
    let soldAt: String?
    let addedAt: String?
    let copy: Copy?

    static let fields = """
    id
    price
    listingUrl
    notes
    status
    salePrice
    soldAt
    addedAt
    copy { \(Copy.fields) }
    """
}

struct SellListStats: Codable {
    let activeCount: Int?
    let soldCount: Int?
    let totalAskingValue: Double?
    let totalSoldValue: Double?
}

/// A price typed into a field. Empty is no price; a comma works as the decimal point.
struct TypedPrice {
    let value: Double?
    let isValid: Bool

    init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let number = Double(trimmed)
        value = number
        isValid = trimmed.isEmpty || (number.map { $0 >= 0 && $0.isFinite } ?? false)
    }

    /// A saved price as the field starts with it: "25" or "24.99"
    static func text(_ value: Double?) -> String {
        guard let value else { return "" }
        // Int(exactly:) is nil past Int.max, where Int(_:) would trap on a 19-digit price
        if value == value.rounded(), let whole = Int(exactly: value) { return String(whole) }
        return String(format: "%.2f", value)
    }
}
