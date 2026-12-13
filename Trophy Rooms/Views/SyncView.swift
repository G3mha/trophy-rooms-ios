import SwiftUI
import AuthenticationServices
import Supabase

/// The platforms a player can bring games and achievements in from, Steam so
/// far; the iOS side of the web /sync page. Opened from the account sheet.
struct SyncView: View {
    private static let syncTimes = """
    query MySyncTimes {
      me { id steamSyncedAt }
    }
    """
    private struct SyncTimes: Decodable { let steamSyncedAt: String? }

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    // Fetched from the server (not the session) so a platform connected a moment ago shows
    @State private var user: User?
    @State private var loadError: String?
    @State private var connecting = false
    @State private var connectError: String?
    // Nil until it loads, or if it fails: the row just leaves the date out
    @State private var steamSyncedAt: String?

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
        // Again on return from Steam sync, which may have just synced
        .onAppear { Task { await loadSyncTimes() } }
        // Linking Steam ends in an auth event
        .onReceive(NotificationCenter.default.publisher(for: .init("AuthUserDidChange"))) { _ in
            Task { await loadUser() }
        }
    }

    private func list(for user: User) -> some View {
        let steam = user.identities?.first { $0.provider == AuthManager.steamProvider }
        let name = steam?.identityData?["preferred_username"]?.stringValue
            ?? steam?.identityData?["name"]?.stringValue

        return List {
            Section {
                if steam != nil {
                    NavigationLink(destination: SteamSyncView()) {
                        steamRow(
                            name.map { "Connected as \($0)" } ?? "Connected",
                            lastSync: steamSyncedAt.flatMap { DateFormatting.relative($0) }
                        )
                    }
                } else {
                    HStack {
                        steamRow("Not connected")
                        Spacer()
                        if connecting {
                            ProgressView()
                        } else {
                            Button("Connect") { Task { await connect() } }
                        }
                    }
                    // Keeps the tap on the button instead of the whole row
                    .buttonStyle(.secondary)
                }
            }
            .themedGroupedRows()
        }
        .listStyle(.insetGrouped)
        .themedGroupedList()
        .alert("Couldn’t connect Steam", isPresented: Binding(get: { connectError != nil }, set: { if !$0 { connectError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(connectError ?? "")
        }
    }

    private func steamRow(_ status: String, lastSync: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image("SteamLogo")
                .resizable()
                .frame(width: 20, height: 20)
                .foregroundStyle(Theme.text)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Steam")
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
                if let lastSync {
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
        steamSyncedAt = response?["me"]?.steamSyncedAt
    }

    private func connect() async {
        connecting = true
        connectError = nil
        do {
            try await authManager.linkSteam { url in
                try await webAuthenticationSession.authenticate(
                    using: url,
                    callback: .customScheme(AuthManager.callbackURL.scheme ?? ""),
                    additionalHeaderFields: [:]
                )
            }
            Haptics.success()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closed Steam's page - not an error
        } catch {
            connectError = error.localizedDescription
        }
        connecting = false
    }
}
