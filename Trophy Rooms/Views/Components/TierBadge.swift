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

struct TierBadge: View {
    let tier: AchievementTier

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [tier.secondaryAccentColor, tier.accentColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(tier == .PLATINUM ? 0.42 : 0.18), lineWidth: tier == .PLATINUM ? 1.4 : 1)
                )

            if tier == .PLATINUM {
                Image(systemName: "sparkles")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(Color.black.opacity(0.55))
            } else {
                Circle()
                    .fill(Color.white.opacity(0.5))
                    .frame(width: 4, height: 4)
                    .offset(x: -3, y: -3)
            }
        }
        .frame(width: tier == .PLATINUM ? 20 : 16, height: tier == .PLATINUM ? 20 : 16)
        .shadow(
            color: tier == .PLATINUM
                ? tier.accentColor.opacity(0.55)
                : tier == .GOLD
                    ? tier.accentColor.opacity(0.25)
                    : .clear,
            radius: tier == .PLATINUM ? 7 : 4,
            y: 1
        )
        .accessibilityLabel(Text(tier.accessibilityLabel))
    }
}
