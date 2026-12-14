import SwiftUI

/// Brings the viewer's RetroAchievements games in as emulated runs, with
/// every unlock ticked. Until the account is linked, it shows the link steps
/// instead. Opened from Account settings.
struct RetroAchievementsSyncView: View {
    private static let linkedQuery = """
    query RetroAchievementsLinked {
      me { id retroAchievementsUsername }
    }
    """
    private struct Linked: Decodable { let retroAchievementsUsername: String? }

    /// Where people find their web API key, under Keys
    static let settingsURL = URL(string: "https://retroachievements.org/settings")!

    /// Nil until loaded; "" when not linked
    @State private var username: String?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let username, !username.isEmpty {
                ConsoleSyncView(
                    platform: .retroAchievements,
                    title: "RetroAchievements sync",
                    unmatchedNote: "They aren’t in our catalog yet, RetroAchievements names them differently from us, or they’re hacks, subsets or on consoles we don’t have."
                ) { status, retry in
                    switch status {
                    case "NOT_LINKED":
                        RetroAchievementsLinkView { Task { await load() } }
                    case "KEY_REFUSED":
                        RetroAchievementsLinkView(
                            notice: "RetroAchievements didn’t accept your saved API key. It may have been reset. Link again with your current key."
                        ) { Task { await load() } }
                    case "UNAVAILABLE":
                        EmptyStateView(
                            icon: .gamepad,
                            title: "RetroAchievements sync isn’t available right now",
                            subtitle: "Try again in a few minutes.",
                            actionTitle: "Try again",
                            action: retry
                        )
                    default:
                        EmptyStateView(
                            icon: .gamepad,
                            title: "RetroAchievements didn’t share any games",
                            subtitle: "Sync brings in games you’ve started that have a RetroAchievements set.",
                            actionTitle: "Try again",
                            action: retry
                        )
                    }
                }
            } else if username != nil {
                RetroAchievementsLinkView { Task { await load() } }
            } else if let loadError {
                ErrorStateView(loadError) {
                    self.loadError = nil
                    Task { await load() }
                }
            } else {
                CabinetLoadingView("Loading RetroAchievements")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .navigationTitle(username?.isEmpty == false ? "RetroAchievements sync" : "Link RetroAchievements")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        do {
            let response: [String: Linked] = try await NetworkService.shared.fetch(query: Self.linkedQuery)
            username = response["me"]?.retroAchievementsUsername ?? ""
        } catch {
            loadError = error.localizedDescription
        }
    }
}

/// Linking: the username and the person's own web API key, checked with
/// RetroAchievements in one step. We read progress with their key, as RA asks
/// of other apps, so nobody gives us a password.
private struct RetroAchievementsLinkView: View {
    var notice: String?
    let onLinked: () -> Void

    @State private var username = ""
    @State private var apiKey = ""
    @State private var busy = false
    @State private var error: String?

    private var ready: Bool {
        !username.trimmingCharacters(in: .whitespaces).isEmpty && !apiKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        List {
            if let notice {
                Section {
                    Text(notice).foregroundStyle(Theme.text2)
                }
            }
            Section {
                TextField("RetroAchievements username", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(busy)
                TextField("Web API key", text: $apiKey)
                    .font(.body.monospaced())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit { Task { await link() } }
                    .disabled(busy)
                Button { Task { await link() } } label: {
                    HStack {
                        Text("Link RetroAchievements")
                        if busy { Spacer(); ProgressView() }
                    }
                }
                .disabled(busy || !ready)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your web API key is under Keys in your RetroAchievements settings. Copy the whole key. It only reads what’s already public on your profile, and we keep it encrypted.")
                    Link("Open RetroAchievements settings", destination: RetroAchievementsSyncView.settingsURL)
                }
            }
            if let error {
                Section {
                    Text(error).foregroundStyle(Theme.text2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedGroupedList()
    }

    private func link() async {
        guard !busy, ready else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let response: [String: RetroAchievementsLinkAPI.Link] = try await NetworkService.shared.fetch(
                query: RetroAchievementsLinkAPI.link, variables: ["username": username, "apiKey": apiKey]
            )
            let result = response["linkRetroAchievements"]
            if result?.success == true {
                Haptics.success()
                onLinked()
            } else {
                error = result?.error?.message ?? "Something went wrong. Try again in a moment."
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
