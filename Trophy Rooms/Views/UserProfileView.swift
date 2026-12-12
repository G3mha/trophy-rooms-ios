import SwiftUI

struct UserProfileView: View {
    @StateObject private var viewModel = UserProfileViewModel()
    let userId: String
    let userName: String?

    var body: some View {
        Group {
            // A loaded profile stays up while it reloads (every return to this screen)
            if let user = viewModel.user {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        ProfileHeader(user: user)
                            .padding(.horizontal)

                        // Shelves pad themselves to the gutter so their rows scroll edge to edge
                        ProfileShowcases(profile: user.profile)

                        if !viewModel.runs.isEmpty {
                            PlayingSection(runs: viewModel.runs)
                                .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
            } else if viewModel.isLoading {
                CabinetLoadingView("Loading profile...", layout: .detail)
            } else if let error = viewModel.errorMessage {
                ErrorStateView(error) {
                    Task {
                        await viewModel.fetchUserProfile(userId: userId)
                    }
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
                ProfileStat(value: "\(user.gamesPlayedCount)", label: "Games")
                if let stats = user.stats {
                    ProfileStat(value: UserProfileViewModel.completionText(stats.completionRate), label: "Completion")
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

/// The runs the player has under way, each opening its game
private struct PlayingSection: View {
    let runs: [Run]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Playing")
                    .font(Theme.display(22, relativeTo: .title2))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text("\(runs.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.text3)
            }
            .padding(.bottom, 6)
            ForEach(Array(runs.enumerated()), id: \.element.id) { index, run in
                if index > 0 {
                    Hairline()
                }
                // Numbered among only the runs shown here, "Run N" would disagree with the player's own count
                RunRow(run: run, runsOfRelease: [], opensRun: false)
            }
        }
    }
}
