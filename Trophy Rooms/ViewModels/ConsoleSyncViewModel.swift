import Foundation
import Observation

/// Xbox or PlayStation sync: preview the viewer's titles, pick the new ones to
/// import, and sync them in batches of 10, with synced titles played since
/// their last sync added on.
@Observable
final class ConsoleSyncViewModel {
    let platform: ConsoleSyncPlatform
    /// Nil until loaded
    private(set) var preview: ConsoleSyncPreview?
    private(set) var loadError: String?
    /// Nil until the player changes a pick: until then, every new title is picked
    private var changedPicks: Set<String>?
    /// Titles synced so far and in all, while a sync runs
    private(set) var progress: (done: Int, total: Int)?
    /// Set once a sync wrote something; the screen shows the summary
    private(set) var results: [ConsoleSyncResult.Game]?
    /// The platform's names for the titles in the last sync, for the summary
    private(set) var names: [String: String] = [:]
    /// Why a batch was refused, shown in an alert
    var syncError: String?

    init(platform: ConsoleSyncPlatform) {
        self.platform = platform
    }

    var fresh: [ConsoleSyncGame] { preview?.games.filter { !$0.synced } ?? [] }
    var synced: [ConsoleSyncGame] { preview?.games.filter(\.synced) ?? [] }
    var picks: Set<String> { changedPicks ?? Set(fresh.map(\.id)) }
    var toSync: [ConsoleSyncGame] { fresh.filter { picks.contains($0.id) } + synced.filter(\.playedSinceSync) }
    var isSyncing: Bool { progress != nil }

    func load() async {
        loadError = nil
        do {
            let response: [String: ConsoleSyncPreview] = try await NetworkService.shared.fetch(query: platform.previewQuery)
            preview = response[platform.previewField]
        } catch {
            if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                loadError = error.localizedDescription
            }
        }
    }

    func toggle(_ id: String) {
        var next = picks
        if next.contains(id) { next.remove(id) } else { next.insert(id) }
        changedPicks = next
    }

    func sync() async {
        let games = toSync
        var done: [ConsoleSyncResult.Game] = []
        names = Dictionary(games.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        progress = (0, games.count)
        syncError = nil
        for batch in ConsoleSyncPlatform.batches(games.map(\.id)) {
            let result: ConsoleSyncResult?
            do {
                let response: [String: ConsoleSyncResult] = try await NetworkService.shared.fetch(
                    query: platform.syncMutation, variables: ["ids": batch]
                )
                result = response[platform.syncField]
            } catch {
                syncError = error.localizedDescription
                break
            }
            guard let result, result.success else {
                // The preview expired (it lasts 15 minutes), or Xbox needs signing in again: load it again
                syncError = result?.error?.message ?? "Something went wrong. Try again in a moment."
                await load()
                break
            }
            done += result.games
            progress = (done.count, games.count)
        }
        progress = nil
        if !done.isEmpty {
            results = done
            changedPicks = nil
        }
    }

    /// Back to the titles after the summary, with the synced ones moved over
    func syncMore() async {
        results = nil
        await load()
    }
}
