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

    /// "Nintendo Switch · Cartridge · Europe · Nintendo Selects"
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

    /// "Cartridge, box and manual · Near mint", "Sealed · Mint", or "Digital"
    var summary: String {
        let parts = [
            hasDisc == true ? product?.mediumLabel.lowercased() : nil,
            hasBox == true ? "box" : nil,
            hasManual == true ? "manual" : nil,
            hasExtras == true ? "extras" : nil,
        ].compactMap { $0 }
        let has = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1] : parts.first ?? ""
        let what: String
        if product?.format == .DIGITAL {
            what = "Digital"
        } else if isSealed == true {
            what = "Sealed"
        } else {
            what = has.prefix(1).uppercased() + has.dropFirst()
        }
        return [what, condition?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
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
        return value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value)
    }
}
