import Foundation
import Observation

/// The play journal: the viewer's sessions by day and their totals, and the
/// runs a new session can be logged to. A run started from the journal goes
/// through its one RunTick.
@Observable
final class PlayJournalViewModel {
    struct DayGroup: Identifiable {
        let dayKey: String
        let label: String
        let totalMinutes: Int
        let sessions: [PlaySession]

        var id: String { dayKey }
    }

    /// Nil until loaded
    private(set) var sessions: [PlaySession]?
    private(set) var stats: PlayStats?
    /// Why the sessions didn't load; never shown as "no sessions"
    private(set) var loadError: String?
    /// The viewer's runs, most recently updated first; nil until loaded
    private(set) var runs: [Run]?
    private(set) var runsFailed = false
    /// The last failed delete, for the screen to show
    var error: String?
    let runTick = RunTick()

    /// Sessions grouped by the day they were played, newest day first
    var dayGroups: [DayGroup] {
        var order: [String] = []
        var grouped: [String: [PlaySession]] = [:]
        for session in sessions ?? [] {
            if grouped[session.dayKey] == nil {
                order.append(session.dayKey)
            }
            grouped[session.dayKey, default: []].append(session)
        }
        return order.map { key in
            let daySessions = grouped[key] ?? []
            return DayGroup(
                dayKey: key,
                label: Self.dayLabel(for: key),
                totalMinutes: daySessions.reduce(0) { $0 + ($1.minutes ?? 0) },
                sessions: daySessions
            )
        }
    }

    // MARK: - Loading

    func load() async {
        if sessions == nil { loadError = nil }
        do {
            let response: JournalResponse = try await fetch(Self.journalQuery, [:])
            sessions = response.myPlaySessions ?? []
            stats = response.myPlayStats
            loadError = nil
        } catch {
            // A reload that fails keeps what's on screen
            if sessions == nil, !Self.cancelled(error) { loadError = error.localizedDescription }
        }
    }

    func loadRuns() async {
        runsFailed = false
        do {
            let response: RunsResponse = try await fetch(Self.runsQuery, [:])
            runs = response.myRuns ?? []
        } catch {
            if !Self.cancelled(error) { runsFailed = runs == nil }
        }
    }

    /// A run the run editor started, so it can be picked
    func started(_ run: Run) {
        runs?.removeAll { $0.id == run.id }
        runs?.insert(run, at: 0)
    }

    // MARK: - Writes

    /// Throws the server's reason when it refuses
    func log(runId: String, playedOn: Date, minutes: Int, notes: String) async throws {
        var input: [String: Any] = ["runId": runId, "playedOn": DateFormatting.releaseDateString(playedOn), "minutes": minutes]
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { input["notes"] = trimmed }
        try await write(Self.logSession, ["input": input], \.logPlaySession, or: "Couldn’t log the session.")
        await load()
    }

    /// Throws the server's reason when it refuses
    func update(id: String, playedOn: Date, minutes: Int, notes: String) async throws {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let input: [String: Any] = [
            "playedOn": DateFormatting.releaseDateString(playedOn),
            "minutes": minutes,
            "notes": trimmed.isEmpty ? NSNull() : trimmed,
        ]
        try await write(Self.updateSession, ["id": id, "input": input], \.updatePlaySession, or: "Couldn’t save the session.")
        await load()
    }

    func delete(id: String) async {
        error = nil
        do {
            try await write(Self.deleteSession, ["id": id], \.deletePlaySession, or: "Couldn’t delete the session.")
            await load()
        } catch {
            if !Self.cancelled(error) { self.error = error.localizedDescription }
        }
    }

    private func write(
        _ document: String,
        _ variables: [String: Any],
        _ field: KeyPath<WriteResponse, SessionWrite?>,
        or fallback: String
    ) async throws {
        let response: WriteResponse = try await fetch(document, variables)
        guard response[keyPath: field]?.success == true else {
            throw Refusal(errorDescription: response[keyPath: field]?.error?.message ?? fallback)
        }
    }

    private func fetch<T: Decodable>(_ query: String, _ variables: [String: Any]) async throws -> T {
        try await NetworkService.shared.fetch(query: query, variables: variables)
    }

    static func cancelled(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    // MARK: - Days

    /// Local days, to say "Today" and "Yesterday"
    private static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let dayDisplayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")
        return formatter
    }()

    /// A session's day was picked on the device, so it's compared with the device's today
    static func dayLabel(for dayKey: String) -> String {
        let today = dayKeyFormatter.string(from: Date())
        let yesterday = dayKeyFormatter.string(from: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        if dayKey == today { return "Today" }
        if dayKey == yesterday { return "Yesterday" }
        guard let date = dayKeyFormatter.date(from: dayKey) else { return dayKey }
        return dayDisplayFormatter.string(from: date)
    }

    // MARK: - Documents

    private static let journalQuery = """
    query PlayJournal {
        myPlaySessions {
            id
            playedOn
            minutes
            notes
            createdAt
            run {
                id
                release {
                    id
                    coverUrl
                    platform { id name slug }
                    edition { id game { id slug title coverUrl } }
                }
            }
        }
        myPlayStats { totalMinutes sessionCount daysLogged currentStreakDays thisWeekMinutes }
    }
    """

    private static let runsQuery = """
    query JournalRuns {
        myRuns {
            id
            status
            startedAt
            release {
                id
                coverUrl
                platform { id name slug }
                edition { id game { id slug title coverUrl } }
            }
        }
    }
    """

    private static let logSession = """
    mutation LogPlaySession($input: LogPlaySessionInput!) {
        logPlaySession(input: $input) {
            success
            error { code message field }
        }
    }
    """

    private static let updateSession = """
    mutation UpdatePlaySession($id: ID!, $input: UpdatePlaySessionInput!) {
        updatePlaySession(id: $id, input: $input) {
            success
            error { code message field }
        }
    }
    """

    private static let deleteSession = """
    mutation DeletePlaySession($id: ID!) {
        deletePlaySession(id: $id) {
            success
            error { code message field }
        }
    }
    """

    private struct JournalResponse: Decodable {
        let myPlaySessions: [PlaySession]?
        let myPlayStats: PlayStats?
    }

    private struct RunsResponse: Decodable { let myRuns: [Run]? }

    struct SessionWrite: Decodable {
        let success: Bool?
        let error: MutationError?
    }

    struct WriteResponse: Decodable {
        let logPlaySession: SessionWrite?
        let updatePlaySession: SessionWrite?
        let deletePlaySession: SessionWrite?
    }

    /// The server said no; its reason is the message
    struct Refusal: LocalizedError {
        let errorDescription: String?
    }
}
