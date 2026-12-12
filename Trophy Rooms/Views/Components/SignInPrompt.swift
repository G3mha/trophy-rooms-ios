import SwiftUI

/// Signed-out placeholder for tabs that need an account.
struct SignInPrompt: View {
    let message: String
    let onSignIn: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Text(message)
                .font(.body)
                .foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)

            Button("Sign in", action: onSignIn)
                .buttonStyle(.primary)

            Spacer()
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
    }
}
