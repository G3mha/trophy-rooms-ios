import Foundation
import Observation

/// Steam sync: preview the viewer's Steam games, pick the new ones to import,
/// and sync them in batches of 10, with synced games played since their last
/// sync added on.
@Observable
final class SteamSyncViewModel {
    /// Nil until loaded
    private(set) var preview: SteamSyncPreview?
    private(set) var loadError: String?
    /// Nil until the player changes a pick: until then, the played new games are picked
    private var changedPicks: Set<Int>?
    /// Games synced so far and in all, while a sync runs
    private(set) var progress: (done: Int, total: Int)?
    /// Set once a sync wrote something; the screen shows the summary
    private(set) var results: [SteamSyncResult.Game]?
    /// Steam's names for the games in the last sync, for the summary
    private(set) var names: [Int: String] = [:]
    /// Why a batch was refused, shown in an alert
    var syncError: String?

    var fresh: [SteamSyncGame] { preview?.games.filter { !$0.synced } ?? [] }
    var synced: [SteamSyncGame] { preview?.games.filter(\.synced) ?? [] }
    var picks: Set<Int> { changedPicks ?? Set(fresh.filter { $0.playtimeMinutes > 0 }.map(\.appId)) }
    var toSync: [SteamSyncGame] { fresh.filter { picks.contains($0.appId) } + synced.filter(\.playedSinceSync) }
    var isSyncing: Bool { progress != nil }

    func load() async {
        loadError = nil
        do {
            let response: [String: SteamSyncPreview] = try await NetworkService.shared.fetch(query: SteamSyncAPI.preview)
            preview = response["steamSyncPreview"]
        } catch {
            if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                loadError = error.localizedDescription
            }
        }
    }

    func toggle(_ appId: Int) {
        var next = picks
        if next.contains(appId) { next.remove(appId) } else { next.insert(appId) }
        changedPicks = next
    }

    func sync() async {
        let games = toSync
        var done: [SteamSyncResult.Game] = []
        names = Dictionary(games.map { ($0.appId, $0.name) }, uniquingKeysWith: { first, _ in first })
        progress = (0, games.count)
        syncError = nil
        for batch in SteamSyncAPI.batches(games.map(\.appId)) {
            let result: SteamSyncResult?
            do {
                let response: [String: SteamSyncResult] = try await NetworkService.shared.fetch(
                    query: SteamSyncAPI.sync, variables: ["appIds": batch]
                )
                result = response["syncSteamGames"]
            } catch {
                syncError = error.localizedDescription
                break
            }
            guard let result, result.success else {
                if result?.error?.field == "appIds" {
                    // The preview cache expired (it lasts 15 minutes), so load the games again
                    syncError = "Your Steam games were out of date, so we loaded them again. Sync again to continue."
                    await load()
                } else {
                    syncError = result?.error?.message ?? "Something went wrong. Try again in a moment."
                }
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

    /// Back to the games after the summary, with the synced ones moved over
    func syncMore() async {
        results = nil
        await load()
    }
}
