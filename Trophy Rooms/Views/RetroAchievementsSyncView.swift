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

    /// Where people edit their Motto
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

/// Linking: the username, then a code for the profile's Motto, then a check
/// that it's there. We read progress with our own RetroAchievements key, so
/// nobody gives us a password or their API key.
private struct RetroAchievementsLinkView: View {
    let onLinked: () -> Void

    @State private var username = ""
    @State private var pending: (code: String, username: String)?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        List {
            if let pending {
                Section {
                    Text(pending.code)
                        .font(Theme.display(34, relativeTo: .largeTitle))
                        .tracking(3)
                        .monospacedDigit()
                        .textSelection(.enabled)
                        .accessibilityLabel("Code \(pending.code.map(String.init).joined(separator: " "))")
                    Button { Task { await check() } } label: {
                        HStack {
                            Text("Check Motto")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy)
                    Button("Use another username") {
                        self.pending = nil
                        error = nil
                    }
                    .disabled(busy)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Put this code anywhere in \(pending.username)’s Motto, save it, then check. The code works for 30 minutes.")
                        Link("Open RetroAchievements settings", destination: RetroAchievementsSyncView.settingsURL)
                    }
                }
            } else {
                Section {
                    TextField("RetroAchievements username", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { Task { await start() } }
                        .disabled(busy)
                    Button { Task { await start() } } label: {
                        HStack {
                            Text("Get a code")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy || username.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    Text("We read your RetroAchievements progress with our own key, so you never give us a password or your API key. To show the account is yours, you’ll put a short code in your profile’s Motto.")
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

    private func start() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let response: [String: RetroAchievementsLinkAPI.Start] = try await NetworkService.shared.fetch(
                query: RetroAchievementsLinkAPI.start, variables: ["username": username]
            )
            let result = response["startRetroAchievementsLink"]
            if let result, result.success, let code = result.code, let name = result.username {
                pending = (code, name)
            } else {
                error = result?.error?.message ?? "Something went wrong. Try again in a moment."
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func check() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let response: [String: PlayStationLinkAPI.Result] = try await NetworkService.shared.fetch(query: RetroAchievementsLinkAPI.verify)
            let result = response["verifyRetroAchievementsLink"]
            if result?.success == true {
                Haptics.success()
                onLinked()
            } else {
                let message = result?.error?.message ?? "Something went wrong. Try again in a moment."
                error = message
                // An expired code or too many checks means starting over
                if message.contains("Start linking again") { pending = nil }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
