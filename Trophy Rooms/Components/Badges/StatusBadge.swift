import SwiftUI

/// Badge for displaying game status (Playing, Completed, etc.)
struct GameStatusBadge: View {
    let status: GameStatus

    var body: some View {
        TypeBadge(
            status.displayName,
            icon: status.iconName,
            color: status.badgeColor
        )
    }
}

// MARK: - GameStatus Badge Color Extension

extension GameStatus {
    var badgeColor: Color { Theme.text2 }
}

#Preview {
    VStack(spacing: 8) {
        ForEach(GameStatus.allCases, id: \.self) { status in
            GameStatusBadge(status: status)
        }
    }
    .padding()
}
