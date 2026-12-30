import Foundation
import Observation

/// The Sell list tab: copies for sale and copies sold. The list isn't paged,
/// so it loads whole and sorts on the client; the condition is the copy's.
@Observable
final class SellListViewModel {
    /// Nil until loaded. Listings taken down don't come back.
    private(set) var items: [SellListItem]?
    private(set) var loadError: String?
    /// Nil until loaded, or when the load failed: then the totals line hides
    private(set) var stats: SellListStats?
    var status = SellListItemStatus.ACTIVE {
        // The other tab's copies may not come in that condition
        didSet { if status != oldValue { condition = nil } }
    }
    var condition: ItemCondition?
    private(set) var busyIds: Set<String> = []
    /// The last refused or failed write
    var error: String?

    func load() async {
        if items == nil { loadError = nil }
        async let stats: Void = loadStats()
        do {
            let response: SellListResponse = try await NetworkService.shared.fetch(query: Self.sellListQuery)
            items = response.mySellList ?? []
            loadError = nil
        } catch {
            if items == nil, !isCancellation(error) { loadError = error.localizedDescription }
        }
        await stats
    }

    private func loadStats() async {
        if let response: StatsResponse = try? await NetworkService.shared.fetch(query: Self.statsQuery) {
            stats = response.sellListStats
        }
    }

    // MARK: - What the tab shows

    /// The tabs worth offering: For sale, and Sold once something has
    var statuses: [SellListItemStatus] {
        count(.SOLD) > 0 ? [.ACTIVE, .SOLD] : [.ACTIVE]
    }

    func count(_ status: SellListItemStatus) -> Int { items?.filter { $0.status == status }.count ?? 0 }

    /// The conditions of the shown status's copies, best first
    var conditions: [ItemCondition] {
        let present = Set((items ?? []).filter { $0.status == status }.compactMap { $0.copy?.condition })
        return ItemCondition.allCases.filter(present.contains)
    }

    /// The listing of a copy that's for sale or sold
    func listing(of copyId: String) -> SellListItem? {
        items?.first { $0.copy?.id == copyId }
    }

    /// A tab's items, in the picked order. The condition filters the selected tab only.
    func shown(_ status: SellListItemStatus, _ sort: SellListSortOption) -> [SellListItem] {
        let condition = status == self.status ? condition : nil
        let filtered = (items ?? []).filter { item in
            item.status == status && (condition == nil || item.copy?.condition == condition)
        }
        return Self.sorted(filtered, by: sort)
    }

    /// Ties go by when they were added, newest first, then by id. A missing
    /// price or condition goes last either way.
    static func sorted(_ items: [SellListItem], by sort: SellListSortOption) -> [SellListItem] {
        let rank = Dictionary(uniqueKeysWithValues: ItemCondition.allCases.enumerated().map { ($1, $0) })
        func newer(_ a: SellListItem, _ b: SellListItem) -> Bool { (a.addedAt ?? "", a.id) > (b.addedAt ?? "", b.id) }
        /// Some values first, in order; then nils
        func compare<T: Comparable>(_ x: T?, _ y: T?, descending: Bool, _ a: SellListItem, _ b: SellListItem) -> Bool {
            switch (x, y) {
            case let (x?, y?) where x != y: return descending ? x > y : x < y
            case (nil, _?): return false
            case (_?, nil): return true
            default: return newer(a, b)
            }
        }
        switch sort {
        case .dateAddedDesc:
            return items.sorted(by: newer)
        case .dateAddedAsc:
            return items.sorted { newer($1, $0) }
        case .priceDesc, .priceAsc:
            return items.sorted { a, b in
                let price = { (item: SellListItem) in item.status == .SOLD ? item.salePrice : item.price }
                return compare(price(a), price(b), descending: sort == .priceDesc, a, b)
            }
        case .conditionDesc, .conditionAsc:
            // allCases runs best to worst, so the best has the lowest rank
            return items.sorted { a, b in
                compare(a.copy?.condition.flatMap { rank[$0] }, b.copy?.condition.flatMap { rank[$0] },
                        descending: sort == .conditionAsc, a, b)
            }
        }
    }

    // MARK: - Writes

    /// Takes a listing down. A sold one stays as the record of the sale.
    func remove(_ item: SellListItem) async {
        await write(item) {
            _ = try await sendWrite(CollectionMutations.removeFromSellList, ["id": item.id], \.removeFromSellList, or: "Couldn’t take it off your sell list.")
            self.items?.removeAll { $0.id == item.id }
        }
    }

    /// Runs one item's write once at a time, then reloads the totals
    private func write(_ item: SellListItem, _ body: () async throws -> Void) async {
        guard !busyIds.contains(item.id) else { return }
        busyIds.insert(item.id)
        error = nil
        defer { busyIds.remove(item.id) }
        do {
            try await body()
            await loadStats()
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
        }
    }

    private static let sellListQuery = """
    query MySellList {
        mySellList(orderBy: ADDED_AT_DESC) { \(SellListItem.fields) }
    }
    """

    private static let statsQuery = """
    query SellListStats {
        sellListStats { totalAskingValue totalSoldValue }
    }
    """

    private struct SellListResponse: Decodable { let mySellList: [SellListItem]? }
    private struct StatsResponse: Decodable { let sellListStats: SellListStats? }
}
