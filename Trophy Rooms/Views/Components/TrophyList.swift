import SwiftUI

// The trophy list pieces the game and DLC screens share: the filter, the
// controls above a list, one folding list, and the trophy row itself.

extension Array where Element == Achievement {
    // The backend awards the Platinum, so progress counts never include it
    var withoutPlatinum: [Achievement] {
        filter { $0.tier != .PLATINUM }
    }
}

extension Array where Element == AchievementSet {
    var hasTrophyDescriptions: Bool {
        contains { $0.achievements.contains { !($0.description ?? "").isEmpty } }
    }
}

enum TrophyFilter: String, CaseIterable {
    case all = "All"
    case notEarned = "Not earned"
    case earned = "Earned"

    func shows(_ achievement: Achievement) -> Bool {
        switch self {
        case .all: return true
        case .notEarned: return achievement.isCompleted != true
        case .earned: return achievement.isCompleted == true
        }
    }

    var emptyText: String {
        self == .earned ? "Nothing earned yet." : "All earned."
    }
}

extension View {
    // A trophy section sits on the page with no box (sections are divided by
    // hairlines). Kept so the game and DLC screens compile until the port.
    func trophyCard() -> some View {
        self
    }
}

// The filter (only a signed-in player has anything earned to filter by) and
// the switch that reveals every description at once
struct TrophyControls: View {
    let showsFilter: Bool
    @Binding var filter: TrophyFilter
    let showsReveal: Bool
    @Binding var revealsDescriptions: Bool

    var body: some View {
        if showsFilter || showsReveal {
            VStack(alignment: .trailing, spacing: 6) {
                if showsFilter {
                    Picker("Show", selection: $filter) {
                        ForEach(TrophyFilter.allCases, id: \.self) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if showsReveal {
                    Button {
                        Motion.animate(.easeInOut(duration: 0.2)) { revealsDescriptions.toggle() }
                    } label: {
                        Label(
                            revealsDescriptions ? "Hide descriptions" : "Show descriptions",
                            systemImage: revealsDescriptions ? "eye.slash" : "eye"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text2)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

// One trophy list, folded behind its name and count
struct TrophyListView: View {
    let achievementSet: AchievementSet
    let filter: TrophyFilter
    let revealsDescriptions: Bool
    let isAuthenticated: Bool
    let onToggle: (Achievement) -> Void
    @State private var isExpanded: Bool

    init(
        achievementSet: AchievementSet,
        filter: TrophyFilter,
        revealsDescriptions: Bool,
        isAuthenticated: Bool,
        startsExpanded: Bool = false,
        onToggle: @escaping (Achievement) -> Void
    ) {
        self.achievementSet = achievementSet
        self.filter = filter
        self.revealsDescriptions = revealsDescriptions
        self.isAuthenticated = isAuthenticated
        self.onToggle = onToggle
        _isExpanded = State(initialValue: startsExpanded)
    }

    private var counted: [Achievement] {
        achievementSet.achievements.withoutPlatinum
    }

    private var countText: String {
        if isAuthenticated {
            return "\(counted.filter { $0.isCompleted == true }.count) of \(counted.count)"
        }
        return counted.count == 1 ? "1 trophy" : "\(counted.count) trophies"
    }

    private var visible: [Achievement] {
        achievementSet.achievements.filter(filter.shows)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Hairline()

            Button {
                Motion.animate(.easeInOut(duration: 0.24)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.text2)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))

                    Text(achievementSet.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 8)

                    Text(countText)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.text3)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Hides the trophies" : "Shows the trophies")

            if isExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    if achievementSet.achievements.isEmpty {
                        Text("No trophies in this list yet.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    } else if visible.isEmpty {
                        Text(filter.emptyText)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                    } else {
                        ForEach(Array(visible.enumerated()), id: \.element.id) { index, achievement in
                            if index > 0 {
                                Hairline()
                            }
                            AchievementRow(
                                achievement: achievement,
                                tracksProgress: isAuthenticated,
                                // The backend awards the Platinum, so it shows without a tick
                                canToggle: isAuthenticated && achievement.tier != .PLATINUM,
                                revealsDescription: revealsDescriptions,
                                onToggle: { onToggle(achievement) }
                            )
                        }
                    }
                }
                // Plain fade: a move transition slides ghost rows across
                // neighboring content while the container resizes
                .transition(.opacity)
            }
        }
    }
}

struct AchievementRow: View {
    let achievement: Achievement
    // Signed in, so earned and not yet earned look different
    let tracksProgress: Bool
    let canToggle: Bool
    // Shows the description without the per-trophy reveal
    let revealsDescription: Bool
    let onToggle: () -> Void
    // When the player earned it; nil shows no date (old bulk imports have none)
    var earnedAt: Date? = nil

    // Descriptions can spoil the game, so each one stays hidden until asked for
    @State private var showsDescription = false

    private var hasDescription: Bool {
        !(achievement.description ?? "").isEmpty
    }

    private var isCompleted: Bool {
        achievement.isCompleted == true
    }

    private var isLocked: Bool {
        tracksProgress && !isCompleted
    }

    private var tier: AchievementTier {
        achievement.tier ?? .BRONZE
    }

    var body: some View {
        HStack(spacing: 10) {
            if canToggle {
                Button(action: onToggle) {
                    ZStack {
                        if isCompleted {
                            Circle()
                                .fill(Theme.text)
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.bg)
                        } else {
                            Circle()
                                .strokeBorder(Theme.text2, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 24, height: 24)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCompleted ? "Mark as not earned" : "Mark as earned")
                .accessibilityValue(achievement.title)
                .accessibilityAddTraits(isCompleted ? [.isSelected] : [])
            }

            TrophyIcon(url: achievement.iconUrl, tier: tier, isLocked: isLocked)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(achievement.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isLocked ? Theme.text2 : Theme.text)
                        .accessibilityLabel("\(achievement.title), \(tier.accessibilityLabel)")

                    if hasDescription && !revealsDescription {
                        Button {
                            Motion.animate(.easeInOut(duration: 0.15)) { showsDescription.toggle() }
                        } label: {
                            Image(systemName: showsDescription ? "eye.slash" : "eye")
                                .font(.caption)
                                .foregroundStyle(Theme.text2)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                                // A 44pt tap target that still lays out at 28pt,
                                // so the title row doesn't grow
                                .padding(-8)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showsDescription ? "Hide description" : "Show description")
                        .accessibilityValue(achievement.title)
                    }
                }

                if revealsDescription || showsDescription, let description = achievement.description, !description.isEmpty {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                }

                HStack(spacing: 8) {
                    // The title's label already names the tier for VoiceOver
                    TierBadge(tier: tier)
                        .accessibilityHidden(true)

                    if isCompleted, let earnedAt {
                        Text(earnedAt, format: .dateTime.day().month().year())
                            .font(.caption2)
                            .foregroundStyle(Theme.text3)
                    }

                    if let earnedPercent = achievement.earnedPercent {
                        Text("\(earnedPercent.formatted(.number.precision(.fractionLength(0...1))))% of players")
                            .font(.caption2)
                            .foregroundStyle(Theme.text3)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 60)
    }
}

// The tier shows as a 1pt ring around the icon, with a 2pt gap. A trophy not
// earned yet goes grey and dim inside it, and the ring keeps its color.
private struct TrophyIcon: View {
    let url: String?
    let tier: AchievementTier
    let isLocked: Bool

    var body: some View {
        RemoteImage(url: url) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 16))
                .foregroundStyle(tier.tierColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surface)
        }
        .frame(width: 40, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        // Matches the web's grayscale brightness-[0.65]: SwiftUI's .brightness
        // adds, the web's multiplies
        .saturation(isLocked ? 0 : 1)
        .colorMultiply(isLocked ? Color(white: 0.65) : .white)
        .padding(3)
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(tier.tierColor, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}
