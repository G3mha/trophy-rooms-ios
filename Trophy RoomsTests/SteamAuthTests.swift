import Foundation
import Testing
@testable import Trophy_Rooms

// The Steam URL is the SDK's Google URL with the provider swapped
struct SteamAuthTests {
    private let google = URL(string: "https://x.supabase.co/auth/v1/authorize?provider=google&redirect_to=trophyrooms://auth-callback&code_challenge=abc&code_challenge_method=s256")!

    @Test func signInSwapsOnlyTheProvider() throws {
        let url = try #require(AuthManager.steamURL(from: google))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.path == "/auth/v1/authorize")
        #expect(items.first { $0.name == "provider" }?.value == "custom:steam")
        #expect(items.first { $0.name == "code_challenge" }?.value == "abc")
        #expect(items.first { $0.name == "redirect_to" }?.value == "trophyrooms://auth-callback")
    }

    @Test func linkingUsesTheIdentityEndpointAndSkipsTheRedirect() throws {
        let url = try #require(AuthManager.steamURL(from: google, linking: true))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.path == "/auth/v1/user/identities/authorize")
        #expect(items.first { $0.name == "skip_http_redirect" }?.value == "true")
        #expect(items.first { $0.name == "provider" }?.value == "custom:steam")
    }

    @Test func aNonGoogleURLIsRejected() {
        #expect(AuthManager.steamURL(from: URL(string: "https://x.supabase.co/auth/v1/authorize?provider=apple")!) == nil)
    }
}
