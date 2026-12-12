import SwiftUI

/// One bar split into a segment per tier (each as wide as that tier's share
/// of the list, filled to its earned fraction), over one line of per-tier
/// counts. The Platinum never counts: a PLATINUM entry is dropped.
/// The total goes elsewhere on the screen, once, in the display font.
struct TierProgress: View {
    // The spec sketched `tiers` as tuples; a small struct reads better at call sites.
    struct Tier {
        let tier: AchievementTier
        let earned: Int
        let total: Int
    }

    let tiers: [Tier]
    let showsEarned: Bool

    init(tiers: [Tier], showsEarned: Bool) {
        self.tiers = tiers
        self.showsEarned = showsEarned
    }

    /// Width share and fill fraction per tier, in the order given, skipping tiers with total 0.
    static func segments(_ tiers: [Tier]) -> [(tier: AchievementTier, share: Double, fill: Double)] {
        let counted = tiers.filter { $0.tier != .PLATINUM && $0.total > 0 }
        let sum = counted.reduce(0) { $0 + $1.total }
        guard sum > 0 else { return [] }
        return counted.map { tier in
            (
                tier: tier.tier,
                share: Double(tier.total) / Double(sum),
                fill: min(max(Double(tier.earned) / Double(tier.total), 0), 1)
            )
        }
    }

    private var counted: [Tier] {
        tiers.filter { $0.tier != .PLATINUM && $0.total > 0 }
    }

    private let gap: CGFloat = 2

    var body: some View {
        let segments = Self.segments(tiers)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                let width = max(0, geometry.size.width - gap * CGFloat(max(segments.count - 1, 0)))
                HStack(spacing: gap) {
                    ForEach(segments.indices, id: \.self) { index in
                        let segment = segments[index]
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(segment.tier.tierColor)
                                    .frame(width: width * segment.share * segment.fill)
                            }
                            .frame(width: width * segment.share)
                    }
                }
            }
            .frame(height: 4)

            // Wraps at large text sizes instead of truncating
            FlowLayout(spacing: 12) {
                ForEach(counted.indices, id: \.self) { index in
                    let tier = counted[index]
                    HStack(spacing: 4) {
                        Text(showsEarned ? "\(tier.earned) / \(tier.total)" : "\(tier.total)")
                            .foregroundStyle(Theme.text2)
                        Text(tier.tier.rawValue.capitalized)
                            .foregroundStyle(tier.tier.tierColor)
                    }
                }
            }
            .font(.footnote.monospacedDigit())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            counted.map { tier in
                let name = tier.tier.rawValue.capitalized
                return showsEarned ? "\(tier.earned) of \(tier.total) \(name)" : "\(tier.total) \(name)"
            }
            .joined(separator: ", ")
        )
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 32) {
        TierProgress(
            tiers: [
                .init(tier: .GOLD, earned: 2, total: 3),
                .init(tier: .SILVER, earned: 0, total: 7),
                .init(tier: .BRONZE, earned: 15, total: 30),
            ],
            showsEarned: true
        )
        TierProgress(
            tiers: [
                .init(tier: .GOLD, earned: 0, total: 3),
                .init(tier: .SILVER, earned: 0, total: 7),
                .init(tier: .BRONZE, earned: 0, total: 30),
            ],
            showsEarned: false
        )
    }
    .padding()
    .background(Theme.bg)
}
