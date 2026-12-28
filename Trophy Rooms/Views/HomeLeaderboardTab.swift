import SwiftUI

// MARK: - Leaderboard Tab

struct LeaderboardTab: View {
    @ObservedObject var viewModel: LeaderboardViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LeaderboardSectionContent(viewModel: viewModel)
            }
            .padding()
            .fillsScrollView(when: !showsRows)
        }
        .contentMargins(.bottom, 100, for: .scrollContent)
    }

    private var showsRows: Bool {
        guard !viewModel.isLoading, viewModel.errorMessage == nil else { return false }
        return viewModel.selectedType == .fastest ? !viewModel.fastestEntries.isEmpty : !viewModel.entries.isEmpty
    }
}

// MARK: - Leaderboard Section Content

private struct LeaderboardSectionContent: View {
    @ObservedObject var viewModel: LeaderboardViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Leaderboard type tabs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(LeaderboardType.allCases) { type in
                        Button {
                            viewModel.selectedType = type
                            Task {
                                await viewModel.fetchLeaderboard()
                            }
                        } label: {
                            FilterChip(title: type.title, isActive: viewModel.selectedType == type)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Leaderboard content
            if viewModel.isLoading {
                CabinetLoadingView("Loading leaderboard...", layout: .leaderboard(hasSubtitles: viewModel.selectedType == .fastest))
            } else if let error = viewModel.errorMessage {
                ErrorStateView(error) {
                    Task { await viewModel.fetchLeaderboard() }
                }
                .padding(.vertical, 40)
            } else if viewModel.selectedType == .fastest {
                if viewModel.fastestEntries.isEmpty {
                    noEntries
                } else {
                    FastestCompletionsPreview(entries: Array(viewModel.fastestEntries.prefix(5)))
                }
            } else {
                if viewModel.entries.isEmpty {
                    noEntries
                } else {
                    LeaderboardPreview(entries: Array(viewModel.entries.prefix(5)))
                }
            }
        }
    }

    private var noEntries: some View {
        EmptyStateView(icon: viewModel.selectedType.emptyStateIcon, title: "No entries yet")
    }
}

private struct LeaderboardPreview: View {
    let entries: [LeaderboardEntry]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 {
                    Hairline()
                }
                NavigationLink(destination: UserProfileView(userId: entry.userId, userName: entry.userName)) {
                    LeaderboardRow(entry: entry)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Rank, avatar and name: the start of every leaderboard row
private struct LeaderboardPlayer: View {
    @EnvironmentObject private var authManager: AuthManager
    let rank: Int
    let userId: String
    let userName: String?
    let displayName: String
    /// A second line under the name, such as the game for fastest completions
    var subtitle: String? = nil

    private var isYou: Bool {
        userId.lowercased() == authManager.userId
    }

    /// The top three take the tier colors; that's the only colored rank
    private var rankColor: Color {
        switch rank {
        case 1: return Theme.gold
        case 2: return Theme.silver
        case 3: return Theme.bronze
        default: return Theme.text3
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(rankColor)
                .frame(minWidth: 24, alignment: .leading)

            ProfileAvatar(url: nil, name: userName, userId: userId, size: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(displayName)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if isYou {
                        Text("(you)")
                            .foregroundStyle(Theme.text3)
                            .fixedSize()
                    }
                }
                .font(.subheadline)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                }
            }
        }
    }
}

private struct LeaderboardRow: View {
    let entry: LeaderboardEntry

    var body: some View {
        HStack(spacing: 12) {
            LeaderboardPlayer(rank: entry.rank, userId: entry.userId, userName: entry.userName, displayName: entry.displayName)

            Spacer(minLength: 8)

            Text("\(entry.value)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
                .fixedSize()
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct FastestCompletionsPreview: View {
    let entries: [FastestCompletionEntry]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 {
                    Hairline()
                }
                NavigationLink(destination: UserProfileView(userId: entry.userId, userName: entry.userName)) {
                    FastestRow(entry: entry)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct FastestRow: View {
    let entry: FastestCompletionEntry

    var formattedTime: String {
        let hours = Int(entry.completionTimeHours)
        if hours < 1 {
            let minutes = Int(entry.completionTimeHours * 60)
            return "\(minutes)m"
        } else if hours < 24 {
            return "\(hours)h"
        } else {
            let days = hours / 24
            return "\(days)d"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            LeaderboardPlayer(
                rank: entry.rank,
                userId: entry.userId,
                userName: entry.userName,
                displayName: entry.displayName,
                subtitle: [entry.gameTitle, entry.platformName].compactMap { $0 }.joined(separator: ", ")
            )

            Spacer(minLength: 8)

            Text(formattedTime)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
                .fixedSize()
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
