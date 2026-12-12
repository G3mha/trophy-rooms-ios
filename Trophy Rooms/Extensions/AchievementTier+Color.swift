import SwiftUI

// MARK: - AchievementTier Color Extension

extension AchievementTier {
    /// Returns the SwiftUI Color for this tier
    var tierColor: Color {
        switch self {
        case .BRONZE: return Theme.bronze
        case .SILVER: return Theme.silver
        case .GOLD: return Theme.gold
        case .PLATINUM: return Theme.platinum
        }
    }
}
