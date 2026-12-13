import SwiftUI
import AuthenticationServices

/// Brings the viewer's Xbox games in as runs, with their achievements ticked.
/// Xbox only lets us read them for an hour after a Microsoft sign-in, so the
/// screen asks for one when the API has no fresh token. Opened from Account settings.
struct XboxSyncView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var showSync = false
    @State private var reload = 0
    @State private var signingIn = false
    @State private var signInError: String?

    // What the API's Xbox sign-in sends back in ?error=
    private static let signInErrors = [
        "no_xbox_profile": "Your Microsoft account has no Xbox profile.",
        "child_account": "Xbox needs a parent’s permission for this account.",
    ]

    var body: some View {
        ConsoleSyncView(
            platform: .xbox,
            title: "Xbox sync",
            unmatchedNote: "They aren’t in our catalog yet, or they’re Xbox 360 games, which sync can’t bring in yet.",
            reload: reload
        ) { status, retry in
            switch status {
            case "NOT_CONNECTED":
                EmptyStateView(
                    icon: "link",
                    title: "Connect Xbox first",
                    subtitle: "Connect your Xbox account in Connected accounts in Account settings, then come back here to bring in your games.",
                    actionTitle: "Open Account settings"
                ) { showSync = true }
            case "NEEDS_AUTHORIZATION":
                EmptyStateView(
                    icon: "gamecontroller",
                    title: "Sign in with Xbox",
                    subtitle: "Xbox lets us read your games and achievements for an hour after you sign in.",
                    actionTitle: signingIn ? "Signing in…" : "Sign in with Xbox"
                ) { Task { await signIn() } }
            default:
                EmptyStateView(
                    icon: "gamecontroller",
                    title: "Xbox didn’t share any games",
                    subtitle: "Play a game on Xbox, or check that your Xbox privacy settings let others see your game history. Then try again.",
                    actionTitle: "Try again",
                    action: retry
                )
            }
        }
        .navigationDestination(isPresented: $showSync) { AccountView() }
        .alert("Couldn’t sign in with Xbox", isPresented: Binding(get: { signInError != nil }, set: { if !$0 { signInError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(signInError ?? "")
        }
    }

    /// Microsoft sign-in through the API's bridge, which keeps the Xbox token and comes back to the app
    private func signIn() async {
        guard !signingIn, let url = NetworkService.shared.apiURL("/auth/xbox/connect?return=ios") else { return }
        signingIn = true
        defer { signingIn = false }
        do {
            let callback = try await webAuthenticationSession.authenticate(
                using: url,
                callback: .customScheme(AuthManager.callbackURL.scheme ?? ""),
                additionalHeaderFields: [:]
            )
            let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "error" }?.value
            if let code, code != "cancelled" {
                signInError = Self.signInErrors[code] ?? "Try again in a moment."
                return
            }
            reload += 1
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closed Microsoft's page - not an error
        } catch {
            signInError = error.localizedDescription
        }
    }
}
