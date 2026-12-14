import SwiftUI

// MARK: - Inline Tab Picker

/// A compact row of section icons for the navigation bar's leading slot, so
/// switching sections costs no vertical space at all.
///
/// Deliberately has no glass background of its own: the navigation bar already
/// provides one. The selected icon is `text` on a lighter circle; the rest are
/// `text2`.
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
                    Motion.animate(.snappy(duration: 0.25)) {
                        selectedTab = tab.value
                    }
                }
            }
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
