import SwiftUI

// MARK: - Active underline

extension View {
    /// The 1pt `text` line under the active tab or filter
    func activeUnderline(_ isActive: Bool) -> some View {
        overlay(alignment: .bottom) {
            Rectangle()
                .fill(isActive ? Theme.text : .clear)
                .frame(height: 1)
        }
    }
}

// MARK: - Filter Pill (with count)

/// A text filter segment with its count in `text3`; the active one is `text`
/// with an underline. `color` is kept so callers compile, and is ignored.
struct FilterPill: View {
    let title: String
    let count: Int
    let isSelected: Bool
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? Theme.text : Theme.text2)
                Text("\(count)")
                    .monospacedDigit()
                    .foregroundStyle(Theme.text3)
            }
            .font(.subheadline)
            .padding(.vertical, 6)
            .activeUnderline(isSelected)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Filter Chip (without count)

/// A text filter segment for toggles (Sealed, Complete) and menu labels
/// (Platform, Region). `activeColor` is kept so callers compile, and is ignored.
struct FilterChip: View {
    let title: String
    let isActive: Bool
    var activeColor: Color = .accentColor

    var body: some View {
        Text(title)
            .font(.subheadline.weight(isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? Theme.text : Theme.text2)
            .padding(.vertical, 6)
            .activeUnderline(isActive)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

// MARK: - Filter Bar Container

/// A horizontally scrolling container for filter pills/chips.
struct FilterBarContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                content
            }
            .padding(.horizontal)
        }
    }
}

extension View {
    /// Controls pinned under the nav bar, like a page's sort controls and filter pills. Unlike a
    /// VStack above the scroll view, content scrolls under them and the soft scroll edge effect
    /// fades it behind them, as behind the bar itself, so the page has no fixed header block.
    /// The page takes the full height, so its empty states stay centered.
    func pinnedControls(@ViewBuilder _ controls: () -> some View) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: 0) { controls() }
            }
    }
}

// MARK: - Common Filter Colors

/// Standard color for the "All" filter pill when selected.
let filterAllColor = Color.gray
