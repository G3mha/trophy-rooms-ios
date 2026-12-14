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

/// The nav bar's sort menu, shared by Library and Collection: a system menu with the sort choices,
/// Group by platform where a list groups, and the list's filters where it has any (pickers with
/// `.pickerStyle(.menu)`, so each is a submenu). With filters, its icon is the filter icon, on the
/// tab picker's selection circle while one is on, so the bar shows the list is narrowed.
struct SortMenu<T: SortOptionProtocol, Filters: View>: View {
    @Binding var sort: T
    var groupByPlatform: Binding<Bool>?
    private let offersFilters: Bool
    private let isFiltered: Bool
    private let filters: Filters

    init(
        sort: Binding<T>,
        groupByPlatform: Binding<Bool>? = nil,
        offersFilters: Bool,
        isFiltered: Bool,
        @ViewBuilder filters: () -> Filters
    ) {
        _sort = sort
        self.groupByPlatform = groupByPlatform
        self.offersFilters = offersFilters
        self.isFiltered = isFiltered
        self.filters = filters()
    }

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
            if offersFilters {
                Section("Filter") {
                    filters
                }
            }
        } label: {
            Image(systemName: offersFilters ? "line.3.horizontal.decrease" : "arrow.up.arrow.down")
                .barIcon()
                .barSelection(isFiltered)
        }
        .accessibilityLabel(offersFilters ? "Sort and filter" : "Sort")
        .accessibilityValue(isFiltered ? "\(sort.title), filtered" : sort.title)
    }
}

extension SortMenu where Filters == EmptyView {
    /// A list that only sorts, like Library
    init(sort: Binding<T>, groupByPlatform: Binding<Bool>? = nil) {
        self.init(sort: sort, groupByPlatform: groupByPlatform, offersFilters: false, isFiltered: false) { EmptyView() }
    }
}
