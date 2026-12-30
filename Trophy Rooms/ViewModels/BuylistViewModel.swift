import Foundation
import Observation

/// The Buylist tab: releases and products the viewer wants. The whole list
/// loads once and filters and sorts on the client; the totals come from buylistStats.
@Observable
final class BuylistViewModel {
    /// Nil until loaded
    private(set) var items: [BuylistItem]?
    private(set) var loadError: String?
    /// Nil until loaded, or when the load failed: then the target total hides.
    /// The counts come from the list, which the tabs filter.
    private(set) var stats: BuylistStats?
    var priority: BuylistPriority?
    var kind: BuylistKind?
    /// Items with a write on its way, so their actions can't be sent twice
    private(set) var busyIds: Set<String> = []
    /// The last refused or failed write
    var error: String?

    func load() async {
        if items == nil { loadError = nil }
        async let stats: Void = loadStats()
        do {
            let response: BuylistResponse = try await NetworkService.shared.fetch(query: Self.buylistQuery)
            items = response.myBuylist ?? []
            loadError = nil
        } catch {
            if items == nil, !isCancellation(error) { loadError = error.localizedDescription }
        }
        await stats
    }

    private func loadStats() async {
        if let response: StatsResponse = try? await NetworkService.shared.fetch(query: Self.statsQuery) {
            stats = response.buylistStats
        }
    }

    // MARK: - What the tab shows

    /// The tabs worth offering: All (nil), and the priorities with items
    var priorities: [BuylistPriority?] {
        [nil] + BuylistPriority.allCases.filter { count($0) > 0 }
    }

    /// Nil counts every item
    func count(_ priority: BuylistPriority?) -> Int { items?.filter { priority == nil || $0.priority == priority }.count ?? 0 }
    func count(_ kind: BuylistKind) -> Int { items?.filter { $0.kind == kind }.count ?? 0 }

    func clearFilters() {
        priority = nil
        kind = nil
    }

    /// A tab's filtered items, in the picked order
    func shown(_ priority: BuylistPriority?, _ sort: BuylistSortOption) -> [BuylistItem] {
        let filtered = (items ?? []).filter { item in
            (priority == nil || item.priority == priority) && (kind == nil || item.kind == kind)
        }
        return Self.sorted(filtered, by: sort)
    }

    /// Ties go by when they were added, newest first, then by id. An item with
    /// no target price goes last either way.
    static func sorted(_ items: [BuylistItem], by sort: BuylistSortOption) -> [BuylistItem] {
        let rank: [BuylistPriority: Int] = [.HIGH: 0, .MEDIUM: 1, .LOW: 2]
        func newer(_ a: BuylistItem, _ b: BuylistItem) -> Bool { (a.addedAt ?? "", a.id) > (b.addedAt ?? "", b.id) }
        switch sort {
        case .priorityDesc, .priorityAsc:
            return items.sorted { a, b in
                let (x, y) = (rank[a.priority ?? .LOW] ?? 2, rank[b.priority ?? .LOW] ?? 2)
                if x == y { return newer(a, b) }
                return sort == .priorityDesc ? x < y : x > y
            }
        case .dateAddedDesc:
            return items.sorted(by: newer)
        case .dateAddedAsc:
            return items.sorted { newer($1, $0) }
        case .priceDesc, .priceAsc:
            return items.sorted { a, b in
                switch (a.targetPrice, b.targetPrice) {
                case let (x?, y?) where x != y: return sort == .priceDesc ? x > y : x < y
                case (nil, _?): return false
                case (_?, nil): return true
                default: return newer(a, b)
                }
            }
        }
    }

    // MARK: - Writes

    /// Takes the item off the list. `bought` says it went to the collection
    /// first, so a failure reads differently.
    func remove(_ item: BuylistItem, bought: Bool = false) async {
        guard !busyIds.contains(item.id) else { return }
        busyIds.insert(item.id)
        error = nil
        defer { busyIds.remove(item.id) }
        do {
            _ = try await sendWrite(CollectionMutations.removeFromBuylist, ["id": item.id], \.removeFromBuylist, or: "Couldn’t remove it from your buylist.")
            items?.removeAll { $0.id == item.id }
            await loadStats()
        } catch {
            guard !isCancellation(error) else { return }
            self.error = bought
                ? "Added to your collection, but couldn’t take it off your buylist. \(error.localizedDescription)"
                : error.localizedDescription
        }
    }

    private static let buylistQuery = """
    query MyBuylist {
        myBuylist(orderBy: ADDED_AT_DESC) { \(BuylistItem.fields) }
    }
    """

    private static let statsQuery = """
    query BuylistStats {
        buylistStats { totalTargetCost }
    }
    """

    private struct BuylistResponse: Decodable { let myBuylist: [BuylistItem]? }
    private struct StatsResponse: Decodable { let buylistStats: BuylistStats? }
}
