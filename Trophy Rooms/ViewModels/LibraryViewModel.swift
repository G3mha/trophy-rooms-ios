import Foundation
import Observation

/// The library: the viewer's runs. A release can show twice, since each run is
/// one playthrough.
@Observable
final class LibraryViewModel {
    enum Sort: String, CaseIterable, Identifiable, SortOptionProtocol {
        case updated, newest, oldest, title

        var id: String { rawValue }

        var title: String {
            switch self {
            case .updated: return "Last updated"
            case .newest: return "Newest"
            case .oldest: return "Oldest"
            case .title: return "Title (A-Z)"
            }
        }
    }

    /// The tabs, in the web's order
    static let statuses: [RunStatus] = [.PLAYING, .BACKLOG, .PAUSED, .COMPLETED, .DROPPED]

    /// Nil until loaded
    private(set) var runs: [Run]?
    /// Why the runs didn't load; never shown as an empty library
    private(set) var loadError: String?
    var status = RunStatus.PLAYING

    func load() async {
        if runs == nil { loadError = nil }
        do {
            let response: RunsResponse = try await NetworkService.shared.fetch(query: Self.runsQuery)
            runs = response.myRuns ?? []
            loadError = nil
        } catch {
            // A reload that fails keeps what's on screen
            if runs == nil, !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                loadError = error.localizedDescription
            }
        }
    }

    func count(_ status: RunStatus) -> Int {
        runs?.filter { $0.status == status }.count ?? 0
    }

    /// A tab's runs, in the picked order
    func shown(_ status: RunStatus, _ sort: Sort) -> [Run] {
        Self.sorted(runs?.filter { $0.status == status } ?? [], by: sort)
    }

    /// Ties go by id, so the order never jumps
    static func sorted(_ runs: [Run], by sort: Sort) -> [Run] {
        switch sort {
        case .updated:
            return runs.sorted { ($0.updatedAt ?? "", $0.id) > ($1.updatedAt ?? "", $1.id) }
        case .newest:
            return runs.sorted { ($0.createdAt ?? "", $0.id) > ($1.createdAt ?? "", $1.id) }
        case .oldest:
            return runs.sorted { ($0.createdAt ?? "", $0.id) < ($1.createdAt ?? "", $1.id) }
        case .title:
            return runs.sorted { a, b in
                let order = (a.release?.edition?.game?.title ?? "").localizedCaseInsensitiveCompare(b.release?.edition?.game?.title ?? "")
                return order == .orderedSame ? (a.createdAt ?? "", a.id) < (b.createdAt ?? "", b.id) : order == .orderedAscending
            }
        }
    }

    /// What the run editor did
    func apply(_ outcome: RunEditorSheet.Outcome) {
        switch outcome {
        case .saved(let run):
            if let index = runs?.firstIndex(where: { $0.id == run.id }) {
                runs?[index] = run
            }
        case .deleted(let runId, _):
            runs?.removeAll { $0.id == runId }
        }
    }

    // Run.fields less the ticks, which a library of every run doesn't need
    private static let runsQuery = """
    query LibraryRuns {
        myRuns {
            id
            status
            startedAt
            finishedAt
            completedAt
            createdAt
            updatedAt
            method
            subscription
            notes
            device { id name slug }
            copy { id }
            progress { ticked total }
            release {
                id
                coverUrl
                platform { id name slug }
                edition { id name game { id slug title coverUrl } }
            }
        }
    }
    """

    private struct RunsResponse: Decodable { let myRuns: [Run]? }
}
