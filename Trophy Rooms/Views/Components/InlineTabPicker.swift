import SwiftUI

// MARK: - Inline Tab Picker

/// A compact row of section icons for the navigation bar's leading slot, so
/// switching sections costs no vertical space at all.
///
/// Deliberately has no glass background of its own: the navigation bar already
/// provides one. The selected icon is `text` on a lighter circle; the rest are
/// `text2`. Like the tab bar, a finger dragged across the icons moves the
/// selection to the one under it.
struct InlineTabPicker<Tab: Hashable>: View {
    @Binding var selectedTab: Tab
    let tabs: [InlineTab<Tab>]

    var body: some View {
        BarButtons {
            ForEach(tabs, id: \.value) { tab in
                InlineTabButton(
                    title: tab.title,
                    icon: tab.icon,
                    isSelected: selectedTab == tab.value
                ) {
                    select(tab.value)
                }
            }
        }
        // Alongside the buttons' taps: a tap doesn't move far enough to count as a drag
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { drag in
                    let slot = min(max(Int(drag.location.x / barSlot), 0), tabs.count - 1)
                    select(tabs[slot].value)
                }
        )
    }

    private func select(_ tab: Tab) {
        guard tab != selectedTab else { return }
        Motion.animate(.snappy(duration: 0.25)) {
            selectedTab = tab
        }
    }
}

struct InlineTab<Tab: Hashable>: Identifiable {
    let title: String
    let icon: String
    let value: Tab

    var id: Tab { value }
}

// MARK: - Inline Tab Button

struct InlineTabButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .foregroundStyle(isSelected ? Theme.text : Theme.text2)
                .barIcon()
                // The selected tab sits on a lighter circle, like the tab bar's selection: a plain
                // fill on the bar's glass, inset in the 44pt slot. It fades between tabs.
                .background {
                    Circle()
                        .fill(Theme.lineStrong)
                        .frame(width: 36, height: 36)
                        .opacity(isSelected ? 1 : 0)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
