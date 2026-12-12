import SwiftUI

struct ErrorStateView: View {
    let message: String
    let retryAction: (() -> Void)?

    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 32

    init(_ message: String, retryAction: (() -> Void)? = nil) {
        self.message = message
        self.retryAction = retryAction
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: iconSize))
                .foregroundStyle(Theme.text3)
                .padding(.bottom, 8)
                .accessibilityHidden(true)

            Text("Something went wrong")
                .font(.headline)
                .foregroundStyle(Theme.text)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)

            if let retryAction = retryAction {
                Button("Try again", action: retryAction)
                    .buttonStyle(.secondary)
                    .padding(.top, 16)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("With Retry") {
    ErrorStateView("Couldn’t load this page", retryAction: {})
}

#Preview("Without Retry") {
    ErrorStateView("Something went wrong")
}
