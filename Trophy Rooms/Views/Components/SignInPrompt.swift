import SwiftUI

/// Signed-out placeholder for tabs that need an account: the tab's zero state with a Sign in button.
struct SignInPrompt: View {
    let icon: EmptyStateView.Icon
    let message: String
    let onSignIn: () -> Void

    var body: some View {
        // Signing in is the tab's main action, so it keeps the primary button the shared view's secondary one isn't
        VStack(spacing: 8) {
            EmptyStateView(icon: icon, title: message)
                .fixedSize(horizontal: false, vertical: true)
            Button("Sign in", action: onSignIn)
                .buttonStyle(.primary)
        }
        .centeredOnScreen()
    }
}
