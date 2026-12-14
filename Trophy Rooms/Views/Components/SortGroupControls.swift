import SwiftUI
import Combine

// MARK: - Sort Option Protocol

protocol SortOptionProtocol: CaseIterable, Identifiable, Hashable where AllCases: RandomAccessCollection {
    var title: String { get }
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

// MARK: - Sort Menu

/// The nav bar's sort button, shared by Library and Collection: a system menu with the sort
/// choices and, where a list can be grouped, Group by platform. iOS draws the checkmarks.
struct SortMenu<T: SortOptionProtocol>: View {
    @Binding var sort: T
    var groupByPlatform: Binding<Bool>? = nil

    var body: some View {
        Menu {
            Section("Sort by") {
                Picker("Sort by", selection: $sort) {
                    ForEach(Array(T.allCases), id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
            }
            if let groupByPlatform {
                Section {
                    Toggle("Group by platform", isOn: groupByPlatform)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down").barIcon()
        }
        .accessibilityLabel("Sort")
        .accessibilityValue(sort.title)
    }
}
