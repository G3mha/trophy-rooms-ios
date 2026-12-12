import SwiftUI

// MARK: - Inline Tab Picker

/// A compact row of section icons for the navigation bar's leading slot, so
/// switching sections costs no vertical space at all.
///
/// Deliberately has no glass background of its own: the navigation bar already
/// provides one. The selected icon is `text` with a 1pt underline; the rest
/// are `text2`.
struct InlineTabPicker<Tab: Hashable>: View {
    @Binding var selectedTab: Tab
    let tabs: [InlineTab<Tab>]

    var body: some View {
        HStack(spacing: 0) {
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
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isSelected ? Theme.text : Theme.text2)
                .padding(.vertical, 4)
                .activeUnderline(isSelected)
                // 44pt tap target; the icon and its underline look the same
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
