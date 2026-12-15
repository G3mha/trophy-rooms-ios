import SwiftUI

private enum CollectionTab: Int, Hashable {
    case collection = 0
    case buylist = 1
    case sellList = 2
}

/// The viewer's copies, buylist and sell list, as three paged tabs. A copy
/// opens its product; long-press for its actions.
struct CollectionView: View {
    private enum Sheet: Identifiable {
        case addCopy
        case editCopy(Copy)
        case purchase(BuylistItem)
        case sell(Copy, listing: SellListItem?)
        case sold(SellListItem)

        var id: String {
            switch self {
            case .addCopy: return "add"
            case .editCopy(let copy): return "edit-\(copy.id)"
            case .purchase(let item): return "purchase-\(item.id)"
            case .sell(let copy, _): return "sell-\(copy.id)"
            case .sold(let item): return "sold-\(item.id)"
            }
        }
    }

    @EnvironmentObject private var authManager: AuthManager
    @State private var collection = CollectionViewModel()
    @State private var buylist = BuylistViewModel()
    @State private var sellList = SellListViewModel()
    @StateObject private var collectionSections = ExpandedSectionsState()
    @StateObject private var buylistSections = ExpandedSectionsState()
    @StateObject private var sellListSections = ExpandedSectionsState()
    @State private var showAuth = false
    @State private var selectedTab: CollectionTab = .collection
    @State private var sheet: Sheet?
    @State private var removing: Copy?
    @AppStorage("collection_sortOption") private var collectionSort = CollectionSortOption.titleAsc
    @AppStorage("collection_groupByPlatform") private var collectionGrouped = false
    @AppStorage("buylist_sortOption") private var buylistSort = BuylistSortOption.priorityDesc
    @AppStorage("buylist_groupByPlatform") private var buylistGrouped = false
    @AppStorage("sellList_sortOption") private var sellListSort = SellListSortOption.dateAddedDesc
    @AppStorage("sellList_groupByPlatform") private var sellListGrouped = false

    private let collectionTabs: [InlineTab<CollectionTab>] = [
        InlineTab(title: "Collection", icon: "archivebox.fill", value: .collection),
        InlineTab(title: "Buylist", icon: "cart.fill", value: .buylist),
        InlineTab(title: "Sell list", icon: "tag.fill", value: .sellList),
    ]

    // scrollPosition(id:) needs an optional binding; it reports nil mid-swipe,
    // which must not clear the selected tab.
    private var pagedTabSelection: Binding<CollectionTab?> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                if let newTab {
                    selectedTab = newTab
                }
            }
        )
    }

    var body: some View {
        Group {
            if !authManager.isSignedIn {
                SignInPrompt(icon: .package, message: "Sign in to see your collection") {
                    showAuth = true
                }
            } else {
                // A paging ScrollView instead of TabView(.page): the UIKit-backed
                // pager re-applies the window's bottom safe area inside each page,
                // keeping content from reaching the screen bottom.
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        collectionContent
                            .containerRelativeFrame(.horizontal)
                            .id(CollectionTab.collection)

                        buylistContent
                            .containerRelativeFrame(.horizontal)
                            .id(CollectionTab.buylist)

                        sellListContent
                            .containerRelativeFrame(.horizontal)
                            .id(CollectionTab.sellList)
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollIndicators(.hidden)
                .scrollPosition(id: pagedTabSelection)
                // Extend under the floating tab bar so page content can scroll beneath it.
                .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .background(Theme.bg)
        .navigationBar(title: "Collection") {
            // Sorting and grouping for the shown tab, once it has something to sort
            if hasItems(selectedTab) {
                switch selectedTab {
                case .collection:
                    SortMenu(
                        sort: $collectionSort,
                        groupByPlatform: $collectionGrouped,
                        offersFilters: collection.platforms.count > 1 || collection.regions.count > 1,
                        isFiltered: collection.platformId != nil || collection.region != nil
                    ) { collectionMenuFilters }
                case .buylist:
                    SortMenu(
                        sort: $buylistSort,
                        groupByPlatform: $buylistGrouped,
                        offersFilters: buylistHasBothKinds,
                        isFiltered: buylist.kind != nil
                    ) { buylistMenuFilters }
                case .sellList:
                    SortMenu(
                        sort: $sellListSort,
                        groupByPlatform: $sellListGrouped,
                        offersFilters: sellList.conditions.count > 1,
                        isFiltered: sellList.condition != nil
                    ) { sellListMenuFilters }
                }
            }
            if selectedTab == .collection, collection.copies?.isEmpty == false {
                Button {
                    sheet = .addCopy
                } label: {
                    Image(systemName: "plus").barIcon()
                }
                .accessibilityLabel("Add to collection")
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if authManager.isSignedIn {
                    InlineTabPicker(selectedTab: $selectedTab, tabs: collectionTabs)
                }
            }
        }
        .sheet(isPresented: $showAuth) {
            AuthView()
        }
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet)
        }
        .confirmationDialog(
            "Remove this copy from your collection?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { copy in
            Button("Remove copy", role: .destructive) {
                Task {
                    await collection.remove(copy)
                    // Its listing went with it
                    await sellList.load()
                }
            }
        } message: { _ in
            Text("Runs played from it keep going without it. If it’s on your sell list, that listing goes too, sold or not.")
        }
        .alert("Something went wrong", isPresented: showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(collection.error ?? buylist.error ?? sellList.error ?? "")
        }
        // Again on every return, so changes made on a product or game screen show here
        .task {
            if authManager.isSignedIn {
                async let copies: Void = collection.load()
                async let wanted: Void = buylist.load()
                async let selling: Void = sellList.load()
                _ = await (copies, wanted, selling)
            }
        }
    }

    private var showsError: Binding<Bool> {
        Binding(
            get: { collection.error != nil || buylist.error != nil || sellList.error != nil },
            set: { shown in
                if !shown {
                    collection.error = nil
                    buylist.error = nil
                    sellList.error = nil
                }
            }
        )
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .addCopy:
            AddCopyFlow { outcome in Task { await collection.apply(outcome) } }
        case .editCopy(let copy):
            AddCopyFlow(copy: copy) { outcome in
                Task {
                    await collection.apply(outcome)
                    // The sell list shows the copy's condition, or lost its listing
                    await sellList.load()
                }
            }
        case .purchase(let item):
            purchaseFlow(item)
        case .sell(let copy, let listing):
            AddToSellListSheet(copy: copy, listing: listing) {
                Task {
                    await sellList.load()
                    await collection.load()
                }
            }
        case .sold(let item):
            MarkAsSoldSheet(item: item) {
                Task { await sellList.load() }
            }
        }
    }

    /// "Mark as purchased": the add-a-copy flow on the item's product, or on any
    /// product of its release, then the item comes off the list. Two calls, as on the web.
    @ViewBuilder
    private func purchaseFlow(_ item: BuylistItem) -> some View {
        let done: (AddCopyFlow.Outcome) -> Void = { outcome in
            Task {
                await collection.apply(outcome)
                await buylist.remove(item, bought: true)
            }
        }
        if let product = item.product {
            AddCopyFlow(product: product, onDone: done)
        } else {
            AddCopyFlow(releaseId: item.release?.id, onDone: done)
        }
    }

    // MARK: - Collection

    private func hasItems(_ tab: CollectionTab) -> Bool {
        switch tab {
        case .collection: collection.copies?.isEmpty == false
        case .buylist: buylist.items?.isEmpty == false
        case .sellList: sellList.items?.isEmpty == false
        }
    }

    @ViewBuilder
    private var collectionContent: some View {
        if let copies = collection.copies {
            if copies.isEmpty {
                EmptyStateView(
                    icon: .package,
                    title: "Your collection is empty",
                    subtitle: "Add the games you own, down to the box and manual.",
                    actionTitle: "Add to collection"
                ) {
                    sheet = .addCopy
                }
            } else {
                let shown = collection.shown(collectionSort)
                Group {
                    if shown.isEmpty {
                        filteredEmpty(.package, "No copies match your filters") { collection.clearFilters() }
                    } else {
                        CoverGrid(
                            items: shown,
                            grouped: collectionGrouped,
                            sections: collectionSections,
                            sectionPrefix: "copies",
                            platform: { $0.product?.platform },
                            refresh: { await collection.load() }
                        ) { copy in
                            collectionCell(copy)
                        }
                    }
                }
                .pinnedControls {
                    collectionFilters
                }
            }
        } else if let error = collection.loadError {
            ErrorStateView(error) { Task { await collection.load() } }
        } else {
            CabinetLoadingView("Loading collection", layout: .grid)
        }
    }

    private var collectionFilters: some View {
        FilterBarContainer {
            ForEach(CollectionViewModel.Kind.allCases, id: \.self) { kind in
                let count = collection.count(kind)
                if kind == .all || count > 0 || collection.kind == kind {
                    FilterPill(title: kind.title, count: count, isSelected: collection.kind == kind, color: Theme.text) {
                        collection.kind = kind
                    }
                }
            }
        }
    }

    /// Platform and region, in the nav bar menu, each once the collection spans more than one
    @ViewBuilder
    private var collectionMenuFilters: some View {
        let platforms = collection.platforms
        if platforms.count > 1 {
            Picker("Platform", selection: $collection.platformId) {
                Text("All platforms").tag(String?.none)
                ForEach(platforms) { Text($0.name).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
        }
        let regions = collection.regions
        if regions.count > 1 {
            Picker("Region", selection: $collection.region) {
                Text("All regions").tag(Region?.none)
                ForEach(regions, id: \.self) { Text($0.optionLabel).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
        }
    }

    private func collectionCell(_ copy: Copy) -> some View {
        let product = copy.product
        let listing = sellList.listing(of: copy.id)
        return NavigationLink(value: Route.product(id: product?.id ?? "")) {
            CoverCard(
                coverUrl: product?.coverUrl,
                title: product?.name ?? "Copy",
                platforms: [product?.platform].compactMap { $0 },
                copy: copy
            )
        }
        .buttonStyle(.plain)
        .disabled(product == nil)
        .contextMenu {
            Button {
                sheet = .editCopy(copy)
            } label: {
                Label("Edit copy", systemImage: "pencil")
            }

            switch listing?.status {
            case .ACTIVE?:
                Button {
                    sheet = .sell(copy, listing: listing)
                } label: {
                    Label("Edit listing", systemImage: "tag")
                }
            case .SOLD?:
                EmptyView()
            default:
                Button {
                    sheet = .sell(copy, listing: nil)
                } label: {
                    Label("Sell this copy", systemImage: "tag")
                }
            }

            Divider()

            Button(role: .destructive) {
                removing = copy
            } label: {
                Label("Remove from collection", systemImage: "trash")
            }
        }
    }

    // MARK: - Buylist

    @ViewBuilder
    private var buylistContent: some View {
        if let items = buylist.items {
            if items.isEmpty {
                EmptyStateView(
                    icon: .shoppingCart,
                    title: "Your buylist is empty",
                    subtitle: "Add a game to it from the game’s page."
                )
            } else {
                let shown = buylist.shown(buylistSort)
                Group {
                    if shown.isEmpty {
                        filteredEmpty(.shoppingCart, "No items match your filters") { buylist.clearFilters() }
                    } else {
                        CoverGrid(
                            items: shown,
                            grouped: buylistGrouped,
                            sections: buylistSections,
                            sectionPrefix: "buylist",
                            platform: \.platform,
                            refresh: { await buylist.load() }
                        ) { item in
                            buylistCell(item)
                        }
                    }
                }
                .pinnedControls {
                    buylistFilters
                    if let total = buylist.stats?.totalTargetCost, total > 0 {
                        Text("\(dollars(total)) in target prices")
                            .font(.footnote)
                            .foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                            .padding(.bottom, 4)
                    }
                }
            }
        } else if let error = buylist.loadError {
            ErrorStateView(error) { Task { await buylist.load() } }
        } else {
            CabinetLoadingView("Loading buylist", layout: .grid)
        }
    }

    private var buylistFilters: some View {
        FilterBarContainer {
            FilterPill(title: "All", count: buylist.items?.count ?? 0, isSelected: buylist.priority == nil, color: Theme.text) {
                buylist.priority = nil
            }
            ForEach(BuylistPriority.allCases, id: \.self) { priority in
                let count = buylist.count(priority)
                if count > 0 || buylist.priority == priority {
                    FilterPill(title: priority.displayName, count: count, isSelected: buylist.priority == priority, color: Theme.text) {
                        buylist.priority = buylist.priority == priority ? nil : priority
                    }
                }
            }
        }
    }

    /// Only worth a filter when the list has both kinds
    private var buylistHasBothKinds: Bool {
        buylist.count(.RELEASE) > 0 && buylist.count(.PRODUCT) > 0
    }

    /// Games or products, in the nav bar menu
    @ViewBuilder
    private var buylistMenuFilters: some View {
        if buylistHasBothKinds {
            Picker("Type", selection: $buylist.kind) {
                Text("Games and products").tag(BuylistKind?.none)
                ForEach(BuylistKind.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
        }
    }

    private func buylistCell(_ item: BuylistItem) -> some View {
        let priority = item.priority.map { "\($0.displayName) priority" }
        let target = item.targetPrice.map { "Target \(dollars($0))" }
        return NavigationLink(value: item.route ?? .product(id: "")) {
            CoverCard(
                coverUrl: item.coverUrl,
                title: item.title,
                platforms: [item.platform].compactMap { $0 },
                lines: [[priority, target].compactMap { $0 }.joined(separator: " · ")]
            )
        }
        .buttonStyle(.plain)
        .disabled(item.route == nil)
        .contextMenu {
            Button {
                sheet = .purchase(item)
            } label: {
                Label("Mark as purchased", systemImage: "checkmark.circle")
            }
            .disabled(buylist.busyIds.contains(item.id))

            Divider()

            Button(role: .destructive) {
                Task { await buylist.remove(item) }
            } label: {
                Label("Remove from buylist", systemImage: "trash")
            }
            .disabled(buylist.busyIds.contains(item.id))
        }
    }

    // MARK: - Sell list

    @ViewBuilder
    private var sellListContent: some View {
        if let items = sellList.items {
            if items.isEmpty {
                EmptyStateView(
                    icon: .tag,
                    title: "Your sell list is empty",
                    subtitle: "Long-press a copy in your collection to sell it."
                )
            } else {
                let shown = sellList.shown(sellListSort)
                Group {
                    if shown.isEmpty, sellList.condition != nil {
                        filteredEmpty(.tag, "No items match your filters") { sellList.condition = nil }
                    } else if shown.isEmpty {
                        EmptyStateView(icon: .tag, title: sellList.status == .SOLD ? "Nothing sold yet" : "Nothing for sale right now")
                            .frame(maxHeight: .infinity)
                    } else {
                        CoverGrid(
                            items: shown,
                            grouped: sellListGrouped,
                            sections: sellListSections,
                            sectionPrefix: "sell",
                            platform: { $0.copy?.product?.platform },
                            refresh: { await sellList.load() }
                        ) { item in
                            sellListCell(item)
                        }
                    }
                }
                .pinnedControls {
                    sellListFilters
                    if let line = sellListTotals {
                        Text(line)
                            .font(.footnote)
                            .foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                            .padding(.bottom, 4)
                    }
                }
            }
        } else if let error = sellList.loadError {
            ErrorStateView(error) { Task { await sellList.load() } }
        } else {
            CabinetLoadingView("Loading sell list", layout: .grid)
        }
    }

    /// "$120.00 asking" on the For sale tab, "$95.00 sold" on the Sold tab
    private var sellListTotals: String? {
        guard let stats = sellList.stats else { return nil }
        let total = sellList.status == .SOLD ? stats.totalSoldValue : stats.totalAskingValue
        guard let total, total > 0 else { return nil }
        return sellList.status == .SOLD ? "\(dollars(total)) sold" : "\(dollars(total)) asking"
    }

    private var sellListFilters: some View {
        FilterBarContainer {
            ForEach([SellListItemStatus.ACTIVE, .SOLD], id: \.self) { status in
                let count = sellList.count(status)
                if count > 0 || sellList.status == status {
                    FilterPill(title: status == .SOLD ? "Sold" : "For sale", count: count, isSelected: sellList.status == status, color: Theme.text) {
                        sellList.status = status
                        sellList.condition = nil
                    }
                }
            }
        }
    }

    /// Condition, in the nav bar menu, once the shown items come in more than one
    @ViewBuilder
    private var sellListMenuFilters: some View {
        let conditions = sellList.conditions
        if conditions.count > 1 {
            Picker("Condition", selection: $sellList.condition) {
                Text("Any condition").tag(ItemCondition?.none)
                ForEach(conditions, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
        }
    }

    private func sellListCell(_ item: SellListItem) -> some View {
        let product = item.copy?.product
        let money = item.status == .SOLD
            ? item.salePrice.map { "Sold \(dollars($0))" } ?? "Sold"
            : item.price.map(dollars)
        return NavigationLink(value: Route.product(id: product?.id ?? "")) {
            CoverCard(
                coverUrl: product?.coverUrl,
                title: product?.name ?? "Copy",
                platforms: [product?.platform].compactMap { $0 },
                lines: [[item.copy?.condition?.label, money].compactMap { $0 }.joined(separator: " · ")]
            )
        }
        .buttonStyle(.plain)
        .disabled(product == nil)
        .contextMenu {
            if item.status == .ACTIVE {
                if let copy = item.copy {
                    Button {
                        sheet = .sell(copy, listing: item)
                    } label: {
                        Label("Edit listing", systemImage: "pencil")
                    }
                }
                Button {
                    sheet = .sold(item)
                } label: {
                    Label("Mark as sold", systemImage: "checkmark.circle")
                }
            }
            // "ebay.com/itm/1" has no scheme, so it would open nothing
            if let link = item.listingUrl.flatMap({ URL(string: $0.contains("://") ? $0 : "https://" + $0) }) {
                Link(destination: link) {
                    Label("Open listing", systemImage: "safari")
                }
            }
            if item.status == .ACTIVE {
                Divider()
                Button(role: .destructive) {
                    Task { await sellList.remove(item) }
                } label: {
                    Label("Take off sell list", systemImage: "trash")
                }
                .disabled(sellList.busyIds.contains(item.id))
            }
        }
    }

    // MARK: - Shared

    private func filteredEmpty(_ icon: EmptyStateView.Icon, _ title: String, clear: @escaping () -> Void) -> some View {
        EmptyStateView(icon: icon, title: title, actionTitle: "Clear filters", action: clear)
            .frame(maxHeight: .infinity)
    }
}

/// A cover with its title and up to two lines under it, as the web's cards
private struct CoverCard: View {
    let coverUrl: String?
    let title: String
    var platforms: [Platform] = []
    /// A copy: its shorthand tags the cover, its condition goes under the title
    var copy: Copy?
    var lines: [String?] = []

    var body: some View {
        let shown = lines.compactMap { $0 }.filter { !$0.isEmpty }
        VStack(alignment: .leading, spacing: 4) {
            GameCoverCell(coverUrl: coverUrl, title: title) {
                if let copy {
                    CopyTag(copy: copy)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
            }
            .padding(.bottom, 2)
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.text)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
                .platformIcons(platforms, leading: true)
            if let condition = copy?.condition?.label {
                Text(condition)
                    .font(.caption)
                    .foregroundStyle(Theme.text3)
                    .lineLimit(1)
            }
            ForEach(shown, id: \.self) { line in
                Text(line)
                    .font(.caption)
                    .foregroundStyle(Theme.text3)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([title] + platforms.map(\.name) + [copy?.spokenSummary].compactMap { $0 } + shown).joined(separator: ", "))
    }
}

/// The tabs' cover grid, flat or in platform sections, with pull to refresh
private struct CoverGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    let grouped: Bool
    @ObservedObject var sections: ExpandedSectionsState
    /// Keeps each tab's section ids apart
    let sectionPrefix: String
    let platform: (Item) -> Platform?
    let refresh: () async -> Void
    @ViewBuilder let cell: (Item) -> Cell

    private let columns = GameCoverGridLayout.columns()

    var body: some View {
        ScrollView {
            if grouped {
                let groups = groupedByPlatform(items, platform)
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                        let id = "\(sectionPrefix)_\(group.platform?.id ?? "other")"
                        Section {
                            if sections.isExpanded(id) {
                                grid(group.items)
                                    .padding(.vertical, 12)
                            }
                        } header: {
                            PlatformGridSectionHeader(
                                name: group.platform?.name,
                                slug: group.platform?.slug,
                                count: group.items.count,
                                isExpanded: sections.isExpanded(id),
                                onToggle: { sections.toggle(id) }
                            )
                        }
                    }
                }
                .onAppear {
                    sections.expandAll(groups.map { "\(sectionPrefix)_\($0.platform?.id ?? "other")" })
                }
            } else {
                grid(items)
                    .padding(.vertical, 12)
            }
        }
        .contentMargins(.bottom, 100, for: .scrollContent)
        .refreshable { await refresh() }
    }

    private func grid(_ items: [Item]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(items) { cell($0) }
        }
        .padding(.horizontal)
    }
}
