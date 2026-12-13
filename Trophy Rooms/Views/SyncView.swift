import SwiftUI
import AuthenticationServices
import Supabase

/// The platforms a player can bring games and achievements in from: Steam,
/// Xbox and PlayStation; the iOS side of the web /sync page. Opened from the
/// account sheet.
struct SyncView: View {
    private static let syncTimes = """
    query MySyncTimes {
      me { id steamSyncedAt xboxSyncedAt playStationSyncedAt playStationOnlineId }
    }
    """
    private struct SyncTimes: Decodable {
        let steamSyncedAt: String?
        let xboxSyncedAt: String?
        let playStationSyncedAt: String?
        let playStationOnlineId: String?
    }

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    // Fetched from the server (not the session) so a platform connected a moment ago shows
    @State private var user: User?
    @State private var loadError: String?
    /// The provider being connected
    @State private var connecting: String?
    @State private var connectError: String?
    // Nil until it loads, or if it fails: the rows just leave the dates out
    @State private var times: SyncTimes?

    var body: some View {
        Group {
            if let user {
                list(for: user)
            } else if let loadError {
                ErrorStateView(loadError) {
                    // Clearing the error shows the skeleton while it retries
                    self.loadError = nil
                    Task { await loadUser() }
                }
            } else {
                CabinetLoadingView("Loading sync")
            }
        }
        .background(Theme.bg)
        .navigationTitle("Sync")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadUser() }
        // Again on return from a sync screen, which may have just synced or linked
        .onAppear { Task { await loadSyncTimes() } }
        // Linking Steam or Xbox ends in an auth event
        .onReceive(NotificationCenter.default.publisher(for: .init("AuthUserDidChange"))) { _ in
            Task { await loadUser() }
        }
    }

    private func list(for user: User) -> some View {
        List {
            Section {
                identityRow(user, provider: AuthManager.steamProvider, label: "Steam", lastSync: times?.steamSyncedAt) {
                    SteamSyncView()
                }
                identityRow(user, provider: AuthManager.xboxProvider, label: "Xbox", lastSync: times?.xboxSyncedAt) {
                    XboxSyncView()
                }
                NavigationLink(destination: PlayStationSyncView()) {
                    platformRow(
                        "PlayStation",
                        status: times?.playStationOnlineId.map { "Linked as \($0)" } ?? "Not linked",
                        lastSync: times?.playStationOnlineId == nil ? nil : times?.playStationSyncedAt
                    )
                }
                .swipeActions {
                    if times?.playStationOnlineId != nil {
                        Button("Unlink", role: .destructive) { Task { await unlinkPlayStation() } }
                    }
                }
            }
            .themedGroupedRows()
        }
        .listStyle(.insetGrouped)
        .themedGroupedList()
        .alert("Couldn’t connect", isPresented: Binding(get: { connectError != nil }, set: { if !$0 { connectError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(connectError ?? "")
        }
    }

    /// A platform connected through a Supabase identity: its sync screen once
    /// connected, else a Connect button
    @ViewBuilder
    private func identityRow<Destination: View>(
        _ user: User,
        provider: String,
        label: String,
        lastSync: String?,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        let identity = user.identities?.first { $0.provider == provider }
        let name = identity?.identityData?["preferred_username"]?.stringValue ?? identity?.identityData?["name"]?.stringValue
        if identity != nil {
            NavigationLink(destination: destination()) {
                platformRow(label, status: name.map { "Connected as \($0)" } ?? "Connected", lastSync: lastSync)
            }
        } else {
            HStack {
                platformRow(label, status: "Not connected")
                Spacer()
                if connecting == provider {
                    ProgressView()
                } else {
                    Button("Connect") { Task { await connect(provider) } }
                        .disabled(connecting != nil)
                }
            }
            // Keeps the tap on the button instead of the whole row
            .buttonStyle(.secondary)
        }
    }

    private func platformRow(_ label: String, status: String, lastSync: String? = nil) -> some View {
        HStack(spacing: 12) {
            Group {
                if label == "Steam" {
                    Image("SteamLogo").resizable()
                } else if label == "Xbox" {
                    Image("XboxLogo").resizable()
                } else if label == "PlayStation" {
                    Image("PlayStationLogo").resizable()
                } else {
                    Image(systemName: "gamecontroller")
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 20, height: 20)
            .foregroundStyle(Theme.text)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
                if let lastSync = lastSync.flatMap({ DateFormatting.relative($0) }) {
                    Text("Last synced \(lastSync)")
                        .font(.footnote)
                        .foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private func loadUser() async {
        do {
            user = try await authManager.currentUser()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func loadSyncTimes() async {
        let response: [String: SyncTimes]? = try? await NetworkService.shared.fetch(query: Self.syncTimes)
        times = response?["me"]
    }

    private func connect(_ provider: String) async {
        connecting = provider
        connectError = nil
        let launch: (URL) async throws -> URL = { url in
            try await webAuthenticationSession.authenticate(
                using: url,
                callback: .customScheme(AuthManager.callbackURL.scheme ?? ""),
                additionalHeaderFields: [:]
            )
        }
        do {
            if provider == AuthManager.xboxProvider {
                try await authManager.linkXbox(launch: launch)
            } else {
                try await authManager.linkSteam(launch: launch)
            }
            Haptics.success()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closed the provider's page - not an error
        } catch {
            connectError = error.localizedDescription
        }
        connecting = nil
    }

    /// Imported runs and ticks stay
    private func unlinkPlayStation() async {
        do {
            let response: [String: PlayStationLinkAPI.Result] = try await NetworkService.shared.fetch(query: PlayStationLinkAPI.unlink)
            if response["unlinkPlayStation"]?.success != true {
                connectError = response["unlinkPlayStation"]?.error?.message ?? "Couldn’t unlink PlayStation. Try again in a moment."
            }
        } catch {
            connectError = error.localizedDescription
        }
        await loadSyncTimes()
    }
}
