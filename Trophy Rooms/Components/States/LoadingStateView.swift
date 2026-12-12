import SwiftUI

struct LoadingStateView: View {
    let message: String?

    init(_ message: String? = nil) {
        self.message = message
    }

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(Theme.text2)
            if let message = message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    LoadingStateView("Loading data...")
}
