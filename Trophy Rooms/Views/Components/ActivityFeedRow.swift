import SwiftUI

/// One entry in an activity feed: an SF Symbol, the player's name with the
/// relative date on the same row, and one line of text. No box: callers put
/// a Hairline between rows.
struct ActivityFeedRow: View {
    let activity: ActivityEntry

    init(activity: ActivityEntry) {
        self.activity = activity
    }

    // The API sends "trophy" for a Platinum and "achievement" for one trophy
    private var isPlatinum: Bool {
        activity.type.lowercased() == "trophy"
    }

    private var icon: String {
        isPlatinum ? "trophy.fill" : "star.fill"
    }

    private var iconColor: Color {
        if isPlatinum { return Theme.platinum }
        return activity.achievementTier?.tierColor ?? Theme.text2
    }

    private var formattedDate: String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        if let date = formatter.date(from: activity.earnedAt) {
            let relativeFormatter = RelativeDateTimeFormatter()
            relativeFormatter.unitsStyle = .abbreviated
            return relativeFormatter.localizedString(for: date, relativeTo: Date())
        }

        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: activity.earnedAt) {
            let relativeFormatter = RelativeDateTimeFormatter()
            relativeFormatter.unitsStyle = .abbreviated
            return relativeFormatter.localizedString(for: date, relativeTo: Date())
        }

        return activity.earnedAt
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(iconColor)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(activity.displayName)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(formattedDate)
                        .font(.caption)
                        .foregroundStyle(Theme.text3)
                }

                if isPlatinum {
                    Text("Earned the Platinum in \(activity.gameTitle)")
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                } else {
                    HStack(spacing: 6) {
                        Text(activity.achievementTitle ?? "Trophy")
                            .font(.footnote)
                            .foregroundStyle(Theme.text2)
                            .lineLimit(1)
                        if let tier = activity.achievementTier {
                            TierBadge(tier: tier)
                        }
                    }
                    Text(activity.gameTitle)
                        .font(.footnote)
                        .foregroundStyle(Theme.text3)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
