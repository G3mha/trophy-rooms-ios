import SwiftUI

struct UserProfileView: View {
    @StateObject private var viewModel = UserProfileViewModel()
    @EnvironmentObject private var authManager: AuthManager
    @State private var reporting = false
    @State private var confirmingBlock = false
    @State private var actionError: String?
    let userId: String
    let userName: String?

    var body: some View {
        Group {
            // A loaded profile stays up while it reloads (every return to this screen)
            if let user = viewModel.user, user.isBlockedByMe == true {
                // Only who they are and a way back: no bio, links, showcase or runs
                blockedStub(user)
            } else if let user = viewModel.user {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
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
                EmptyStateView(icon: .user, title: "User not found", subtitle: "This user doesn’t exist or their profile is not available.")
            }
        }
        .background(Theme.bg)
        .navigationTitle(userName ?? "Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if authManager.isSignedIn, viewModel.user != nil, userId != authManager.userId, viewModel.user?.isBlockedByMe != true {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Report", systemImage: "flag") { reporting = true }
                        Button("Block", systemImage: "nosign", role: .destructive) { confirmingBlock = true }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("More")
                }
            }
        }
        .sheet(isPresented: $reporting) {
            ReportSheet(target: .user, targetId: userId)
        }
        .confirmationDialog(
            "Block \(playerDisplayName(viewModel.user?.name, id: userId))?",
            isPresented: $confirmingBlock,
            titleVisibility: .visible
        ) {
            Button("Block", role: .destructive) { Task { await setBlocked(true) } }
        } message: {
            Text("You won’t see each other’s profiles or activity.")
        }
        .alert("Couldn’t do that", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
        .task {
            await viewModel.fetchUserProfile(userId: userId)
        }
    }

    private func blockedStub(_ user: PublicUserWithAchievements) -> some View {
        VStack(spacing: 16) {
            ProfileAvatar(url: user.avatarUrl, name: user.name, userId: user.id, size: 72)
            Text(playerDisplayName(user.name, id: user.id))
                .font(Theme.display(32, relativeTo: .largeTitle))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Button("Unblock") { Task { await setBlocked(false) } }
                .buttonStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func setBlocked(_ blocked: Bool) async {
        actionError = await viewModel.setBlocked(blocked, userId: userId)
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
