import SwiftUI

/// Brings the viewer's PlayStation games in as runs, with their trophies
/// ticked. Until the account is linked, it shows the link steps instead.
/// Opened from Account settings.
struct PlayStationSyncView: View {
    private static let linkedQuery = """
    query PlayStationLinked {
      me { id playStationOnlineId }
    }
    """
    private struct Linked: Decodable { let playStationOnlineId: String? }

    /// The web guide to linking, privacy settings and what sync keeps
    static let guideURL = URL(string: "https://trophyrooms.org/help/link-playstation")!

    /// Nil until loaded; "" when not linked
    @State private var onlineId: String?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let onlineId, !onlineId.isEmpty {
                ConsoleSyncView(
                    platform: .playStation,
                    title: "PlayStation sync",
                    unmatchedNote: "They aren’t in our catalog yet, or PlayStation names them differently from us."
                ) { status, retry in
                    switch status {
                    case "NOT_LINKED":
                        PlayStationLinkView { Task { await load() } }
                    case "PRIVATE":
                        VStack(spacing: 12) {
                            EmptyStateView(
                                icon: .lock,
                                title: "Your trophies are private",
                                subtitle: "In your PlayStation privacy settings, let anyone see your trophies. Then try again.",
                                actionTitle: "Try again",
                                action: retry
                            )
                            // Its own height, so the link sits under it instead of at the bottom of the screen
                            .fixedSize(horizontal: false, vertical: true)
                            Link("Learn more", destination: Self.guideURL)
                                .font(.subheadline)
                        }
                        .centeredOnScreen()
                    case "UNAVAILABLE":
                        EmptyStateView(
                            icon: .gamepad,
                            title: "PlayStation sync isn’t available right now",
                            subtitle: "Try again in a few minutes.",
                            actionTitle: "Try again",
                            action: retry
                        )
                    default:
                        EmptyStateView(
                            icon: .gamepad,
                            title: "PlayStation didn’t share any games",
                            subtitle: "Sync brings in PS5, PS4, PS3 and PS Vita games with trophies.",
                            actionTitle: "Try again",
                            action: retry
                        )
                    }
                }
            } else if onlineId != nil {
                PlayStationLinkView { Task { await load() } }
            } else if let loadError {
                ErrorStateView(loadError) {
                    self.loadError = nil
                    Task { await load() }
                }
            } else {
                CabinetLoadingView("Loading PlayStation")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .navigationTitle(onlineId?.isEmpty == false ? "PlayStation sync" : "Link PlayStation")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        do {
            let response: [String: Linked] = try await NetworkService.shared.fetch(query: Self.linkedQuery)
            onlineId = response["me"]?.playStationOnlineId ?? ""
        } catch {
            loadError = error.localizedDescription
        }
    }
}

/// Linking: the Online ID, then a code for the profile's About Me, then a
/// check that it's there. We read trophies with our own PlayStation account,
/// so nobody gives us a password.
private struct PlayStationLinkView: View {
    let onLinked: () -> Void

    @State private var onlineId = ""
    @State private var pending: (code: String, onlineId: String)?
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
                            Text("Check About Me")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy)
                    Button("Use another Online ID") {
                        self.pending = nil
                        error = nil
                    }
                    .disabled(busy)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Put this code anywhere in \(pending.onlineId)’s About Me, save it, then check. On PS5, it’s in Profile, then Edit profile. You can also use the PlayStation App. The code works for 30 minutes.")
                        Link("Learn more", destination: PlayStationSyncView.guideURL)
                    }
                }
            } else {
                Section {
                    TextField("PlayStation Online ID", text: $onlineId)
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
                    .disabled(busy || onlineId.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("We read your trophies with our own PlayStation account, so you never give us a password. To show the account is yours, you’ll put a short code in your profile’s About Me.")
                        Link("Learn more", destination: PlayStationSyncView.guideURL)
                    }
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
            let response: [String: PlayStationLinkAPI.Start] = try await NetworkService.shared.fetch(
                query: PlayStationLinkAPI.start, variables: ["onlineId": onlineId]
            )
            let result = response["startPlayStationLink"]
            if let result, result.success, let code = result.code, let id = result.onlineId {
                pending = (code, id)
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
            let response: [String: PlayStationLinkAPI.Result] = try await NetworkService.shared.fetch(query: PlayStationLinkAPI.verify)
            let result = response["verifyPlayStationLink"]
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
