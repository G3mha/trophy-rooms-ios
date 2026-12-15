import Foundation

/// Which release and run the Game screen shows, by the web's rules
/// (src/lib/runs.ts). Runs come most recently updated first, as myRuns gives them.
enum Runs {
    /// The release that came out first, undated ones last. Among releases out
    /// the same day, one of the game's default Edition.
    static func firstReleased(_ editions: [Edition]) -> Release? {
        firstReleased(editions.flatMap { $0.releases ?? [] }, defaultIds: defaultReleaseIds(editions))
    }

    /// The same among some of a game's releases, such as the ones a DLC applies to
    static func firstReleased(_ releases: [Release], defaultIds: Set<String>) -> Release? {
        releases.min { a, b in
            // "~" sorts after any ISO date, so undated releases go last
            let (x, y) = (a.releaseDates?.first?.date ?? "~", b.releaseDates?.first?.date ?? "~")
            return x != y ? x < y : defaultIds.contains(a.id) && !defaultIds.contains(b.id)
        }
    }

    /// The ids of the releases of the game's default Edition
    static func defaultReleaseIds(_ editions: [Edition]) -> Set<String> {
        Set(editions.filter { $0.isDefault == true }.flatMap { $0.releases ?? [] }.map(\.id))
    }

    /// The release the screen opens on: the picked one when it's the game's,
    /// else the release of the viewer's most recently updated run that isn't
    /// dropped, else the first one out
    static func selectedRelease(_ editions: [Edition], picked: String?, runs: [Run]) -> Release? {
        selectedRelease(among: editions.flatMap { $0.releases ?? [] }, defaultIds: defaultReleaseIds(editions), picked: picked, runs: runs)
    }

    /// The same among some of a game's releases. A DLC screen passes the ones the DLC applies to.
    static func selectedRelease(among releases: [Release], defaultIds: Set<String>, picked: String?, runs: [Run]) -> Release? {
        let lastPlayed = runs.first { run in run.status != .DROPPED && releases.contains { $0.id == run.release?.id } }
        return [picked, lastPlayed?.release?.id].lazy.compactMap { id in releases.first { $0.id == id } }.first
            ?? firstReleased(releases, defaultIds: defaultIds)
    }

    /// One release's runs, oldest first, so a run keeps its "Run N": by start
    /// date, then by id, which cuid orders by creation. Undated runs go last.
    static func of(_ runs: [Run], releaseId: String?) -> [Run] {
        guard let releaseId else { return [] }
        return runs.filter { $0.release?.id == releaseId }
            .sorted { ($0.startedAt ?? "~", $0.id) < ($1.startedAt ?? "~", $1.id) }
    }

    /// "Run N" among one release's runs, in the order `of` gives them
    static func label(_ run: Run, among releaseRuns: [Run]) -> String {
        "Run \((releaseRuns.firstIndex { $0.id == run.id } ?? 0) + 1)"
    }

    /// "on PlayStation 2, backward compatible". Nil for the usual case, the
    /// release's own platform played natively, so it only says something new.
    static func playedOn(_ run: Run) -> String? {
        playedElsewhere(run).map { "on \($0.device.name)" + ($0.method.map { ", \($0)" } ?? "") }
    }

    /// The device a run is played on and how, when that's news: nil for the release's own
    /// platform played natively
    static func playedElsewhere(_ run: Run) -> (device: Platform, method: String?)? {
        guard let device = run.device, device.id != run.release?.platform?.id || run.method != .NATIVE else { return nil }
        return (device, run.method?.label)
    }

    /// The run ticks go to: the first picked id that's a run of the release,
    /// else the release's most recently updated run that isn't dropped
    static func selected(_ runs: [Run], releaseId: String?, picked: [String?]) -> Run? {
        let ofRelease = runs.filter { releaseId != nil && $0.release?.id == releaseId }
        return picked.lazy.compactMap { id in ofRelease.first { $0.id == id } }.first
            ?? ofRelease.first { $0.status != .DROPPED }
    }

    /// Whether this run holds the release's trophy. A replay never shows an
    /// earlier run's trophy as its own.
    static func holdsTrophy(_ run: Run?, _ trophy: Trophy?) -> Bool {
        guard let run, let holder = trophy?.run?.id else { return false }
        return holder == run.id
    }
}
