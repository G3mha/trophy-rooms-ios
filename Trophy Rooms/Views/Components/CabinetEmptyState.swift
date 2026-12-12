import SwiftUI

/// Zero state for the collection-style tabs: a title and a line of help.
struct CabinetEmptyState: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Spacer()

            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)

            Spacer()
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    CabinetEmptyState(
        title: "Your library is empty",
        message: "Browse games and add them to your library"
    )
    .background(Theme.bg)
}
