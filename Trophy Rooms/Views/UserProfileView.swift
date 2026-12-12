import SwiftUI

struct UserProfileView: View {
    @StateObject private var viewModel = UserProfileViewModel()
    let userId: String
    let userName: String?

    var body: some View {
        Group {
            if viewModel.isLoading {
                CabinetLoadingView("Loading profile...", layout: .detail)
            } else if let error = viewModel.errorMessage {
                ErrorStateView(error) {
                    Task {
                        await viewModel.fetchUserProfile(userId: userId)
                    }
                }
            } else if let user = viewModel.user {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        ProfileHeader(user: user)
                            .padding(.horizontal)

                        // Shelves pad themselves to the gutter so their rows scroll edge to edge
                        ProfileShowcases(profile: user.profile)

                        // Recent achievements
                        if !viewModel.recentAchievements.isEmpty {
                            RecentAchievementsSection(achievements: viewModel.recentAchievements)
                                .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
            } else {
                EmptyStateView(icon: "person.crop.circle.badge.questionmark", title: "User not found")
            }
        }
        .background(Theme.bg)
        .navigationTitle(userName ?? "Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.fetchUserProfile(userId: userId)
        }
    }
}

/// Who the player is, then their numbers once each, then trophies by tier
private struct ProfileHeader: View {
    let user: PublicUserWithAchievements

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                ProfileAvatar(url: user.avatarUrl, name: user.name, userId: user.id, size: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(playerDisplayName(user.name, id: user.id))
                        .font(Theme.display(32, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    if let memberSince {
                        Text("Member since \(memberSince)")
                            .font(.footnote)
                            .foregroundStyle(Theme.text3)
                    }
                }
            }

            ProfileAbout(profile: user.profile)

            Hairline()

            FlowLayout(spacing: 28) {
                ProfileStat(value: "\(user.trophyCount)", label: "Platinums")
                ProfileStat(value: "\(user.achievementCount)", label: "Trophies")
                ProfileStat(value: "\(user.gamesWithAchievementsCount)", label: "Games")
                if let stats = user.stats {
                    ProfileStat(value: "\(Int(stats.completionRate.rounded()))%", label: "Completion")
                }
            }

            if !tiers.isEmpty {
                FlowLayout(spacing: 20) {
                    ForEach(tiers, id: \.tier) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TierBadge(tier: item.tier)
                            Text("\(item.count)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.text)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.count) \(item.tier.rawValue.capitalized)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Gold, silver and bronze totals; empty when the player has none
    private var tiers: [(tier: AchievementTier, count: Int)] {
        guard let stats = user.stats,
              stats.goldCount + stats.silverCount + stats.bronzeCount > 0 else { return [] }
        return [
            (.GOLD, stats.goldCount),
            (.SILVER, stats.silverCount),
            (.BRONZE, stats.bronzeCount),
        ]
    }

    private var memberSince: String? {
        guard let createdAt = user.createdAt else { return nil }
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = parser.date(from: createdAt) ?? {
            parser.formatOptions = [.withInternetDateTime]
            return parser.date(from: createdAt)
        }()
        return date?.formatted(.dateTime.month(.wide).year())
    }
}

/// A big number over its label
private struct ProfileStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.display(28, relativeTo: .title).monospacedDigit())
                .foregroundStyle(Theme.text)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.text3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }
}

private struct RecentAchievementsSection: View {
    let achievements: [UserAchievementItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent Trophies")
                .font(.headline)

            ForEach(achievements) { achievement in
                RecentAchievementRow(item: achievement)
            }
        }
    }
}

private struct RecentAchievementRow: View {
    let item: UserAchievementItem

    var body: some View {
        HStack(spacing: 12) {
            // Achievement icon
            RemoteImage(url: item.achievement.iconUrl, contentMode: .fit) {
                tierColor.opacity(0.3)
                    .overlay(
                        Image(systemName: "trophy.fill")
                            .foregroundColor(tierColor)
                    )
            }
            .frame(width: 40, height: 40)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.achievement.title)
                        .font(.subheadline)
                        .fontWeight(.medium)

                    if let tier = item.achievement.tier {
                        TierBadge(tier: tier)
                    }
                }

                Text(item.achievement.achievementSet.gameFamily.title)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(formattedDate(item.createdAt))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
        .padding()
        .background(Cabinet.card)
        .cornerRadius(12)
    }

    var tierColor: Color {
        guard let tier = item.achievement.tier else { return .gray }
        switch tier {
        case .PLATINUM: return Color(red: 0.898, green: 0.894, blue: 0.886)
        case .GOLD: return Color(red: 1.0, green: 0.84, blue: 0.0)
        case .SILVER: return Color(red: 0.75, green: 0.75, blue: 0.75)
        case .BRONZE: return Color(red: 0.8, green: 0.5, blue: 0.2)
        }
    }

    func formattedDate(_ dateString: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        if let date = formatter.date(from: dateString) {
            let relativeFormatter = RelativeDateTimeFormatter()
            relativeFormatter.unitsStyle = .abbreviated
            return relativeFormatter.localizedString(for: date, relativeTo: Date())
        }

        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: dateString) {
            let relativeFormatter = RelativeDateTimeFormatter()
            relativeFormatter.unitsStyle = .abbreviated
            return relativeFormatter.localizedString(for: date, relativeTo: Date())
        }

        return dateString
    }
}
