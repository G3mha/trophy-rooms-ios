import SwiftUI

/// Badge for displaying bundle type
struct BundleBadge: View {
    let type: BundleType

    var body: some View {
        TypeBadge(
            type.displayName,
            color: type.badgeColor
        )
    }
}

// MARK: - BundleType Badge Extension

extension BundleType {
    var badgeColor: Color { Theme.text2 }
}

#Preview {
    VStack(spacing: 8) {
        ForEach(BundleType.allCases, id: \.self) { type in
            BundleBadge(type: type)
        }
    }
    .padding()
}
