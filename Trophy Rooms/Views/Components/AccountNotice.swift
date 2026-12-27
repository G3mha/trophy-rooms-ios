import SharedAccount
import SwiftUI

extension View {
    /// Floats the one-time notice that the account is shared with Shiny Radar. Put it on a tab's own page.
    func accountNotice() -> some View { modifier(AccountNotice()) }
}

private struct AccountNotice: ViewModifier {
    private static let privacyURL = URL(string: "https://trophyrooms.org/privacy")!

    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var adminViewModel: AdminViewModel
    @Environment(\.openURL) private var openURL
    @State private var showingAccountMenu = false

    func body(content: Content) -> some View {
        content
            .toastNotice {
                // A suspended account has the banner above the tabs instead
                if let userId = authManager.userId, adminViewModel.currentUser?.suspendedAt == nil {
                    SharedAccountNotice(seenKey: "sharedAccountNotice_\(userId)") {
                        showingAccountMenu = true
                    } openPrivacy: {
                        openURL(Self.privacyURL)
                    }
                }
            }
            .sheet(isPresented: $showingAccountMenu) { UserMenuSheet() }
    }
}
