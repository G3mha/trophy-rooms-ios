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
                        // After a jump over a page, VoiceOver still finds it on screen
                        .accessibilityHidden(tab != selection)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: position)
        // Extend under the floating tab bar so page content can scroll beneath it.
        // The pages sit under the nav bar, so its top edge effect is always on.
        // RootView's soft style keeps that invisible over the empty background and
        // fades the content that scrolls under, as on every other screen.
        .ignoresSafeArea(.container, edges: .bottom)
    }
}
