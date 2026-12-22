import Foundation
import Combine
import Supabase
import AuthenticationServices
import CryptoKit
import PostHog

/// Central Supabase auth state and flows. Replaces the Clerk SDK: views
/// observe `isSignedIn`, NetworkService pulls `accessToken()`, and the auth
/// sheet drives the sign-in methods.
@MainActor
final class AuthManager: ObservableObject {
    static let shared = AuthManager()

    let client: SupabaseClient

    @Published private(set) var session: Session?

    var isSignedIn: Bool { session != nil }
    var userId: String? { session?.user.id.uuidString.lowercased() }
    var userEmail: String? { session?.user.email }

    /// The picture Google, Discord, Steam or Xbox gave at sign-in. Nobody else sees it until it's
    /// copied into the profile, so screens show `AdminViewModel.currentUser`'s picture instead.
    var signInPictureURL: URL? {
        let metadata = session?.user.userMetadata
        guard let url = metadata?["avatar_url"]?.stringValue ?? metadata?["picture"]?.stringValue else { return nil }
        // Google hands over a 96px copy, and the size is part of its address
        return URL(string: url.replacingOccurrences(of: "=s\\d+-c$", with: "=s512-c", options: .regularExpression))
    }

    private init() {
        let urlString = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? ""
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String ?? ""

        guard let url = URL(string: urlString) else {
            fatalError("SUPABASE_URL is not configured")
        }

        client = SupabaseClient(supabaseURL: url, supabaseKey: key)

        Task {
            await observeAuthChanges()
        }
    }

    private func observeAuthChanges() async {
        for await (event, session) in client.auth.authStateChanges {
            // Drop the previous account's cached data before publishing the
            // session, so no view can read it for the new one. Sign-out and
            // account deletion both arrive here as `.signedOut`. A nil initial
            // session is not a sign-out: the SDK emits it when an expired token
            // can't refresh offline but keeps the stored session, so the
            // owner's cache stays until a different user actually signs in.
            if event == .signedOut {
                await CacheManager.shared.setOwner(nil)
                PostHogSDK.shared.reset()
            } else if let session {
                let id = session.user.id.uuidString.lowercased()
                await CacheManager.shared.setOwner(id)
                // The Supabase id, same as the web sends, so one person spans both apps
                PostHogSDK.shared.identify(id)
            }

            self.session = session
            NotificationCenter.default.post(name: .init("AuthUserDidChange"), object: nil)
        }
    }

    /// Current access token, refreshing the session if needed
    func accessToken() async -> String? {
        try? await client.auth.session.accessToken
    }

    // MARK: - Email + password

    /// Digits in every code Supabase emails (the project's mailer_otp_length)
    static let emailCodeLength = 6

    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
    }

    /// Returns true when the account still needs email verification
    func signUp(email: String, password: String) async throws -> Bool {
        let response = try await client.auth.signUp(email: email, password: password)
        return response.session == nil
    }

    func verifyEmailCode(email: String, code: String) async throws {
        try await client.auth.verifyOTP(email: email, token: code, type: .signup)
    }

    func resendSignupCode(email: String) async throws {
        try await client.auth.resend(email: email, type: .signup)
    }

    // MARK: - OAuth providers

    /// Web-based Google flow through the Supabase callback; the redirect URL
    /// must be allow-listed in Supabase Auth settings.
    func signInWithGoogle() async throws {
        try await client.auth.signInWithOAuth(provider: .google, redirectTo: Self.callbackURL)
    }

    /// Same as `signInWithGoogle`, for Discord
    func signInWithDiscord() async throws {
        try await client.auth.signInWithOAuth(provider: .discord, redirectTo: Self.callbackURL)
    }

    /// The app's deep link back from Supabase-hosted pages (OAuth, email links)
    static let callbackURL = URL(string: "trophyrooms://auth-callback")!

    /// Supabase's name for the custom Steam OAuth provider. supabase-swift 2.x
    /// has no `Provider` case for it, so the Steam flows go by raw string.
    static let steamProvider = "custom:steam"
    /// The custom Xbox provider, our API's bridge to Microsoft sign-in
    static let xboxProvider = "custom:xbox"

    // shortcut: supabase-swift 2.x can't name custom providers, so Steam and
    // Xbox URLs are built by rewriting the SDK's own Google URL (which also
    // stores the PKCE verifier). Remove when the app moves to supabase-swift 3.
    /// Turns the SDK's Google OAuth URL into the Steam one.
    nonisolated static func steamURL(from googleURL: URL, linking: Bool = false) -> URL? {
        customProviderURL(from: googleURL, provider: steamProvider, linking: linking)
    }

    /// Turns the SDK's Google OAuth URL into a custom provider's. With
    /// `linking`, the URL targets the identity-link endpoint and asks for JSON
    /// instead of a redirect.
    nonisolated static func customProviderURL(from googleURL: URL, provider: String, linking: Bool = false) -> URL? {
        guard var components = URLComponents(url: googleURL, resolvingAgainstBaseURL: false) else { return nil }
        var items = components.queryItems ?? []
        guard let index = items.firstIndex(where: { $0.name == "provider" && $0.value == Provider.google.rawValue }) else {
            return nil
        }
        items[index].value = provider
        if linking {
            guard components.path.hasSuffix("/authorize") else { return nil }
            components.path = String(components.path.dropLast("authorize".count)) + "user/identities/authorize"
            items.append(URLQueryItem(name: "skip_http_redirect", value: "true"))
        }
        components.queryItems = items
        return components.url
    }

    /// `launch` runs Steam's web page and returns the callback URL
    func signInWithSteam(launch: (URL) async throws -> URL) async throws {
        try await signIn(customProvider: Self.steamProvider, launch: launch)
    }

    /// `launch` runs Microsoft's sign-in page and returns the callback URL
    func signInWithXbox(launch: (URL) async throws -> URL) async throws {
        try await signIn(customProvider: Self.xboxProvider, launch: launch)
    }

    private func signIn(customProvider provider: String, launch: (URL) async throws -> URL) async throws {
        let googleURL = try client.auth.getOAuthSignInURL(provider: .google, redirectTo: Self.callbackURL)
        guard let url = Self.customProviderURL(from: googleURL, provider: provider) else { throw AuthManagerError.steamURL }
        try await client.auth.session(from: launch(url))
    }

    /// Fully native Sign in with Apple: system sheet, then the identity
    /// token is exchanged with Supabase (nonce-bound).
    func signInWithApple() async throws {
        try await client.auth.signInWithIdToken(credentials: appleCredentials())
    }

    /// Runs the system Apple sheet and returns its nonce-bound identity token
    private func appleCredentials() async throws -> OpenIDConnectCredentials {
        let rawNonce = Self.randomNonceString()
        let credential = try await AppleCredentialController().requestCredential(
            nonceHash: Self.sha256(rawNonce)
        )

        guard
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8)
        else {
            throw AuthManagerError.missingAppleToken
        }

        return OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: rawNonce)
    }

    // MARK: - Account settings

    /// Fetched from the server: the session's copy lags behind identity
    /// links and email confirmations
    func currentUser() async throws -> User {
        try await client.auth.user()
    }

    /// Secure email change is on, so the switch waits until links sent to
    /// both the old and the new address are opened
    func changeEmail(to email: String) async throws {
        try await client.auth.update(user: UserAttributes(email: email), redirectTo: Self.callbackURL)
    }

    /// Secure password change is on: once the sign-in is over 24 hours old,
    /// Supabase rejects this with `reauthenticationNeeded` until `nonce` is
    /// the code from `sendReauthenticationCode()`. Before that it ignores it.
    func changePassword(to password: String, nonce: String? = nil) async throws {
        try await client.auth.update(user: UserAttributes(password: password, nonce: nonce))
    }

    /// Emails the code `changePassword(to:nonce:)` asks for
    func sendReauthenticationCode() async throws {
        try await client.auth.reauthenticate()
    }

    /// Google or Discord. `launch` runs the provider's web page and returns
    /// the callback URL
    func link(_ provider: Provider, launch: (URL) async throws -> URL) async throws {
        let response = try await client.auth.getLinkIdentityURL(
            provider: provider,
            redirectTo: Self.callbackURL
        )
        try await client.auth.session(from: launch(response.url))
    }

    /// Native Apple sheet, same as sign-in, so no web round trip
    func linkApple() async throws {
        try await client.auth.linkIdentityWithIdToken(credentials: appleCredentials())
    }

    /// Same as `signInWithSteam`, but the authorize call carries the access
    /// token so Supabase links Steam to the signed-in account
    func linkSteam(launch: (URL) async throws -> URL) async throws {
        try await link(customProvider: Self.steamProvider, launch: launch)
    }

    /// Same as `linkSteam`, for Xbox
    func linkXbox(launch: (URL) async throws -> URL) async throws {
        try await link(customProvider: Self.xboxProvider, launch: launch)
    }

    private func link(customProvider provider: String, launch: (URL) async throws -> URL) async throws {
        let googleURL = try client.auth.getOAuthSignInURL(provider: .google, redirectTo: Self.callbackURL)
        guard let linkURL = Self.customProviderURL(from: googleURL, provider: provider, linking: true),
              let token = await accessToken()
        else { throw AuthManagerError.steamURL }

        var request = URLRequest(url: linkURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(Bundle.main.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String, forHTTPHeaderField: "apikey")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let url = (try? JSONDecoder().decode([String: String].self, from: data))?["url"].flatMap(URL.init(string:))
        else {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["msg"]
            throw AuthManagerError.customLink(message)
        }
        try await client.auth.session(from: launch(url))
    }

    func unlink(_ identity: UserIdentity) async throws {
        try await client.auth.unlinkIdentity(identity)
    }

    // MARK: - Session lifecycle

    func signOut() async {
        try? await client.auth.signOut()
    }

    /// Completes flows that return to the app via deep link (magic links)
    func handleDeepLink(_ url: URL) {
        Task {
            try? await client.auth.session(from: url)
        }
    }

    // MARK: - Nonce helpers

    private static func randomNonceString(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length

        while remaining > 0 {
            var random: UInt8 = 0
            let status = SecRandomCopyBytes(kSecRandomDefault, 1, &random)
            if status != errSecSuccess { continue }
            if random < charset.count {
                result.append(charset[Int(random)])
                remaining -= 1
            }
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        let hash = SHA256.hash(data: Data(input.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

enum AuthManagerError: LocalizedError {
    case missingAppleToken
    case steamURL
    case customLink(String?)

    var errorDescription: String? {
        switch self {
        case .missingAppleToken:
            return "Couldn’t get your sign-in from Apple. Try again in a moment."
        case .steamURL:
            return "Couldn’t start that sign-in."
        case .customLink(let message):
            return message ?? "Couldn’t connect that account."
        }
    }
}

// MARK: - Apple credential controller

/// Runs the ASAuthorization flow and bridges it into async/await.
private final class AppleCredentialController: NSObject, ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {

    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?

    func requestCredential(nonceHash: String) async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation

            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.email, .fullName]
            request.nonce = nonceHash

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation?.resume(returning: credential)
        } else {
            continuation?.resume(throwing: AuthManagerError.missingAppleToken)
        }
        continuation = nil
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        continuation?.resume(throwing: error)
        continuation = nil
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        return scene?.keyWindow ?? ASPresentationAnchor()
    }
}
