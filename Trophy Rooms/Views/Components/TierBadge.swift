import SwiftUI

extension AchievementTier {
    var accentColor: Color {
        switch self {
        case .BRONZE: return Theme.bronze
        case .SILVER: return Theme.silver
        case .GOLD: return Theme.gold
        case .PLATINUM: return Theme.platinum
        }
    }

    var secondaryAccentColor: Color {
        switch self {
        case .BRONZE: return Theme.bronze
        case .SILVER: return Theme.silver
        case .GOLD: return Theme.gold
        case .PLATINUM: return Theme.platinum
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .BRONZE: return "Bronze trophy"
        case .SILVER: return "Silver trophy"
        case .GOLD: return "Gold trophy"
        case .PLATINUM: return "Platinum"
        }
    }
}

/// The tier's name, uppercase, in its tier color
struct TierBadge: View {
    let tier: AchievementTier
    @ScaledMetric(relativeTo: .caption2) private var size: CGFloat = 11

    var body: some View {
        Text(tier.rawValue)
            .font(.system(size: size, weight: .semibold))
            .tracking(1.1)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(tier.accentColor)
            .accessibilityLabel(Text(tier.accessibilityLabel))
    }
}
