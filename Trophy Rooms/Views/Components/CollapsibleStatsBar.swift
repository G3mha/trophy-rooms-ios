import SwiftUI

// MARK: - Stat Item

struct StatItem: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let icon: String
    let color: Color
}

// MARK: - Collapsible Stats Bar

struct CollapsibleStatsBar: View {
    let stats: [StatItem]
    let collapsedSummary: String
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Collapsed summary row (always visible, tappable)
            Button {
                Motion.animate(.easeInOut(duration: 0.15)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(collapsedSummary)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                }
                .padding(.horizontal)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Expanded stats, divided by vertical hairlines
            if isExpanded {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(Array(stats.enumerated()), id: \.element.id) { index, stat in
                            if index > 0 {
                                Rectangle()
                                    .fill(Theme.line)
                                    .frame(width: 1)
                            }
                            StatCard(
                                title: stat.title,
                                value: stat.value,
                                icon: stat.icon,
                                color: stat.color
                            )
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                    // The vertical rules would otherwise take every point of height offered
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            Hairline()
        }
    }
}

// MARK: - Stat Card

/// A big number in the display font over its label. `color` is kept so
/// callers compile, and is ignored.
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
                .accessibilityHidden(true)
            Text(value)
                .font(Theme.display(28, relativeTo: .title).monospacedDigit())
                .foregroundStyle(Theme.text)
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.text3)
        }
        .frame(minWidth: 64, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
