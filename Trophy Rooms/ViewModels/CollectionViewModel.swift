import Foundation
import Observation

/// The Collection tab: the viewer's copies. The list isn't paged and there's
/// no stats query, so counts, filters and sorts all come from the list.
@Observable
final class CollectionViewModel {
    /// The kind tabs, as the web has them
    enum Kind: CaseIterable {
        case all, sealed, complete

        var title: String {
            switch self {
            case .all: return "All"
            case .sealed: return "Sealed"
            case .complete: return "Complete"
            }
        }
    }

    /// Nil until loaded
    private(set) var copies: [Copy]?
    /// Why the copies didn't load; never shown as an empty collection
    private(set) var loadError: String?
    var platformId: String?
    var region: Region?
    var kind = Kind.all
    /// The last refused or failed write
    var error: String?

    func load() async {
        if copies == nil { loadError = nil }
        do {
            let response: CopiesResponse = try await NetworkService.shared.fetch(query: Self.copiesQuery)
            copies = response.myCollection ?? []
            loadError = nil
        } catch {
            // A reload that fails keeps what's on screen
            if copies == nil, !isCancellation(error) { loadError = error.localizedDescription }
        }
    }

    // MARK: - What the tab shows

    /// The platforms the copies are on, by name
    var platforms: [Platform] {
        groupedByPlatform(copies ?? []) { $0.product?.platform }.compactMap(\.platform)
    }

    /// The regions the copies are from, in the pickers' order
    var regions: [Region] {
        let present = Set((copies ?? []).compactMap { $0.product?.region })
        return Region.allCases.filter(present.contains)
    }

    /// The tabs worth offering: All, and the kinds with copies
    var kinds: [Kind] {
        Kind.allCases.filter { $0 == .all || count($0) > 0 }
    }

    func count(_ kind: Kind) -> Int { copies?.filter { Self.matches($0, kind) }.count ?? 0 }

    private static func matches(_ copy: Copy, _ kind: Kind) -> Bool {
        switch kind {
        case .all: return true
        case .sealed: return copy.isSealed == true
        case .complete: return copy.isComplete
        }
    }

    func clearFilters() {
        platformId = nil
        region = nil
        kind = .all
    }

    /// A tab's filtered copies, in the picked order
    func shown(_ kind: Kind, _ sort: CollectionSortOption) -> [Copy] {
        let filtered = (copies ?? []).filter { copy in
            (platformId == nil || copy.product?.platform?.id == platformId)
                && (region == nil || copy.product?.region == region)
                && Self.matches(copy, kind)
        }
        return Self.sorted(filtered, by: sort)
    }

    /// Ties go by id, so the order never jumps
    static func sorted(_ copies: [Copy], by sort: CollectionSortOption) -> [Copy] {
        func title(_ copy: Copy) -> String { copy.product?.name ?? "" }
        func byTitle(_ a: Copy, _ b: Copy, ascending: Bool) -> Bool {
            let order = title(a).localizedCaseInsensitiveCompare(title(b))
            if order == .orderedSame { return a.id < b.id }
            return (order == .orderedAscending) == ascending
        }
        switch sort {
        case .titleAsc:
            return copies.sorted { byTitle($0, $1, ascending: true) }
        case .titleDesc:
            return copies.sorted { byTitle($0, $1, ascending: false) }
        case .dateAddedDesc:
            return copies.sorted { ($0.createdAt ?? "", $0.id) > ($1.createdAt ?? "", $1.id) }
        case .dateAddedAsc:
            return copies.sorted { ($0.createdAt ?? "", $0.id) < ($1.createdAt ?? "", $1.id) }
        case .regionAsc:
            let order = Dictionary(uniqueKeysWithValues: Region.allCases.enumerated().map { ($1, $0) })
            return copies.sorted { a, b in
                let ra = a.product?.region.flatMap { order[$0] } ?? Region.allCases.count
                let rb = b.product?.region.flatMap { order[$0] } ?? Region.allCases.count
                return ra == rb ? byTitle(a, b, ascending: true) : ra < rb
            }
        }
    }

    // MARK: - Writes

    func remove(_ copy: Copy) async {
        error = nil
        do {
            _ = try await sendWrite(CollectionMutations.removeCopy, ["id": copy.id], \.removeCopy, or: "Couldn’t remove the copy.")
            copies?.removeAll { $0.id == copy.id }
        } catch {
            if !isCancellation(error) { self.error = error.localizedDescription }
        }
    }

    /// The add-a-copy flow added, saved or removed a copy
    func apply(_ outcome: AddCopyFlow.Outcome) async {
        switch outcome {
        case .changed:
            await load()
        case .added(let copy):
            // New copies come first, as myCollection orders them
            copies?.insert(copy, at: 0)
        case .saved(let copy):
            if let index = copies?.firstIndex(where: { $0.id == copy.id }) { copies?[index] = copy }
        case .removed(let copyId):
            copies?.removeAll { $0.id == copyId }
        }
    }

    private static let copiesQuery = """
    query MyCollection {
        myCollection { \(Copy.fields) }
    }
    """

    private struct CopiesResponse: Decodable { let myCollection: [Copy]? }
}

/// Items in platform sections ordered by name, with the items that have no platform last
func groupedByPlatform<Item>(_ items: [Item], _ platform: (Item) -> Platform?) -> [(platform: Platform?, items: [Item])] {
    var groups: [(platform: Platform?, items: [Item])] = []
    for item in items {
        let itemPlatform = platform(item)
        if let index = groups.firstIndex(where: { $0.platform?.id == itemPlatform?.id }) {
            groups[index].items.append(item)
        } else {
            groups.append((itemPlatform, [item]))
        }
    }
    return groups.sorted { a, b in
        guard let first = a.platform else { return false }
        guard let second = b.platform else { return true }
        return first.name.localizedCaseInsensitiveCompare(second.name) == .orderedAscending
    }
}
