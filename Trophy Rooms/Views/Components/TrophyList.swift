import SwiftUI

// The trophy list pieces the game and DLC screens share: the filter, the
// controls above a list, one folding list, and the trophy row itself.

/// A trophy as either model holds it, the list's or the row's
protocol DescribedTrophy {
    var description: String? { get }
    var tier: AchievementTier? { get }
}

extension DescribedTrophy {
    /// Whether it shows a description. The Platinum never does: its one line is "Earn every trophy".
    var hasDescription: Bool {
        tier != .PLATINUM && !(description ?? "").isEmpty
    }
}

extension Achievement: DescribedTrophy {}
extension CatalogAchievement: DescribedTrophy {}

extension Array where Element == Achievement {
    // The backend awards the Platinum, so progress counts never include it
    var withoutPlatinum: [Achievement] {
        filter { $0.tier != .PLATINUM }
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

// Only a signed-in player has anything earned to filter by
struct TrophyFilterPicker: View {
    @Binding var filter: TrophyFilter

    var body: some View {
        Picker("Show", selection: $filter) {
            ForEach(TrophyFilter.allCases, id: \.self) { filter in
                Text(filter.rawValue).tag(filter)
            }
        }
        .pickerStyle(.segmented)
    }
}

/// Reveals every description at once. It sits on the Trophies label's row, in the label's size.
struct RevealAllButton: View {
    @Binding var reveals: Bool
    // eye.slash is wider than eye: a fixed box keeps the gap to the words the same
    @ScaledMetric(relativeTo: .caption) private var iconWidth: CGFloat = 18

    var body: some View {
        Button {
            Motion.animate(.easeInOut(duration: 0.2)) { reveals.toggle() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: reveals ? "eye.slash" : "eye")
                    .frame(width: iconWidth)
                // Both phrases lay out and the shown one sits on top, so the button keeps the
                // longer one's width. Pinned to the row's end, its icon then never moves.
                ZStack(alignment: .leading) {
                    Text("Show all").hidden()
                    Text("Hide all").hidden()
                    Text(reveals ? "Hide all" : "Show all")
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.text2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            // A 44pt tap target that lays out at the label's height, so the row doesn't grow
            .padding(.vertical, -14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(reveals ? "Hide all descriptions" : "Show all descriptions")
        .accessibilityInputLabels([reveals ? "Hide all" : "Show all"])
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


    private var isCompleted: Bool {
        achievement.isCompleted == true
    }

    private var isLocked: Bool {
        tracksProgress && !isCompleted
    }

    private var tier: AchievementTier {
        achievement.tier ?? .BRONZE
    }

    // "Mar 3, 2026 · 12% of players". No tier name: the icon's frame shows the tier in its color.
    private var detailLine: String? {
        var parts: [String] = []
        if isCompleted, let earnedAt {
            parts.append(earnedAt.formatted(.dateTime.day().month().year()))
        }
        if let earnedPercent = achievement.earnedPercent {
            parts.append("\(earnedPercent.formatted(.number.precision(.fractionLength(0...1))))% of players")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
                Text(achievement.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isLocked ? Theme.text2 : Theme.text)
                    // The tier shows only as the frame's color, so VoiceOver hears it here
                    .accessibilityLabel("\(achievement.title), \(tier.accessibilityLabel)")

                if revealsDescription || showsDescription, achievement.hasDescription, let description = achievement.description {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                }

                if let detailLine {
                    Text(detailLine)
                        .font(.caption)
                        .foregroundStyle(Theme.text3)
                }
            }

            Spacer(minLength: 0)

            // At the row's edge, so the list's eyes line up in one column
            if achievement.hasDescription && !revealsDescription {
                Button {
                    Motion.animate(.easeInOut(duration: 0.15)) { showsDescription.toggle() }
                } label: {
                    Image(systemName: showsDescription ? "eye.slash" : "eye")
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // The glyph meets the hairline's end; the rest of the 44pt target sits in the page margin
                .padding(.trailing, -14)
                .accessibilityLabel(showsDescription ? "Hide description" : "Show description")
                .accessibilityValue(achievement.title)
            }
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
