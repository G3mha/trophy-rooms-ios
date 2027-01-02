import SwiftUI

/// A tab's pages side by side: swipe between them, or set `selection` from
/// the page's own tabs.
///
/// A paging ScrollView instead of TabView(.page): the UIKit-backed pager
/// re-applies the window's bottom safe area inside each page, keeping content
/// from reaching the screen bottom.
struct TabPager<Tab: Hashable, Page: View>: View {
    @Binding var selection: Tab
    let tabs: [Tab]
    @ViewBuilder let page: (Tab) -> Page

    @Environment(\.isInTabPager) private var isNested
    /// The tabs whose list has content under the bars
    @State private var scrolled: Set<Tab> = []

    // scrollPosition(id:) needs an optional binding; it reports nil mid-swipe,
    // which must not clear the selected tab.
    private var position: Binding<Tab?> {
        Binding(
            get: { selection },
            set: { newTab in
                if let newTab {
                    selection = newTab
                }
            }
        )
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(tabs, id: \.self) { tab in
                    page(tab)
                        .containerRelativeFrame(.horizontal)
                        .fadesBehindSideBar()
                        // After a jump over a page, VoiceOver still finds it on screen
                        .accessibilityHidden(tab != selection)
                        .environment(\.isInTabPager, true)
                        .onScrollGeometryChange(for: Bool.self) {
                            $0.contentOffset.y + $0.contentInsets.top > 0
                        } action: { _, isScrolled in
                            if isScrolled {
                                scrolled.insert(tab)
                            } else {
                                scrolled.remove(tab)
                            }
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: position)
        // The selected tab can go away with its last item
        .onChange(of: tabs) { _, tabs in
            if !tabs.contains(selection), let first = tabs.first {
                selection = first
            }
        }
        // Extend under the floating tab bar so page content can scroll beneath it.
        // The pages sit under the nav bar, so its top edge effect is always on.
        // RootView's soft style keeps that invisible over the empty background and
        // fades the content that scrolls under, as on every other screen.
        // It doesn't reach a pager inside another: that one gets the hard band,
        // so it shows only over scrolled content. Hiding the outer pager's effect
        // too would stop the tab bar from shrinking on scroll.
        .scrollEdgeEffectHidden(isNested && !scrolled.contains(selection), for: .top)
        .ignoresSafeArea(.container, edges: .bottom)
    }
}

private extension EnvironmentValues {
    @Entry var isInTabPager = false
}
