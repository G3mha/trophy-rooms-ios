import SwiftUI
import Combine

// MARK: - Sort Option Protocol

protocol SortOptionProtocol: CaseIterable, Identifiable, Hashable where AllCases: RandomAccessCollection {
    var title: String { get }
    var shortTitle: String { get }
}

// MARK: - Platform Section Header

struct PlatformSectionHeader: View {
    let name: String?
    let slug: String?
    let count: Int
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            PlatformHeaderLabel(name: name, slug: slug, count: count, isExpanded: isExpanded)
        }
        .buttonStyle(.plain)
    }
}

/// The platform heading row: the small uppercase label style, with the count
/// in `text3` on the same row
struct PlatformHeaderLabel: View {
    let name: String?
    let slug: String?
    let count: Int
    let isExpanded: Bool

    var body: some View {
        HStack(spacing: 8) {
            if let slug = slug {
                PlatformIcon(slug: slug, size: 16)
            }
            Text(name ?? "Other")
                .textCase(.uppercase)
                .tracking(1.2)
            Text("\(count)")
                .monospacedDigit()
            Spacer()
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.text3)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }
}

// Helper for tracking expanded state
class ExpandedSectionsState: ObservableObject {
    @Published var expandedSections: Set<String> = []

    func isExpanded(_ id: String) -> Bool {
        expandedSections.contains(id)
    }

    func toggle(_ id: String) {
        if expandedSections.contains(id) {
            expandedSections.remove(id)
        } else {
            expandedSections.insert(id)
        }
    }

    func expandAll(_ ids: [String]) {
        expandedSections = Set(ids)
    }
}

// MARK: - Sort Group Controls

struct SortGroupControls<T: SortOptionProtocol>: View {
    @Binding var selectedSortOption: T
    @Binding var groupByPlatform: Bool
    let onSortChanged: () -> Void

    var body: some View {
        HStack {
            // Sort menu (Picker gives native checkmarks)
            Menu {
                Picker("Sort by", selection: $selectedSortOption) {
                    ForEach(Array(T.allCases), id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.caption.weight(.semibold))
                    Text(selectedSortOption.shortTitle)
                        .font(.subheadline)
                }
                .foregroundStyle(Theme.text2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .onChange(of: selectedSortOption) {
                onSortChanged()
            }

            Spacer()

            // Group by platform toggle
            Button {
                groupByPlatform.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: groupByPlatform ? "rectangle.3.group.fill" : "rectangle.3.group")
                        .font(.caption.weight(.semibold))
                    Text("Group")
                        .font(.subheadline.weight(groupByPlatform ? .semibold : .regular))
                }
                .foregroundStyle(groupByPlatform ? Theme.text : Theme.text2)
                .padding(.vertical, 6)
                .activeUnderline(groupByPlatform)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(groupByPlatform ? .isSelected : [])
            .buttonStyle(.plain)
        }
        .padding(.horizontal)
    }
}
