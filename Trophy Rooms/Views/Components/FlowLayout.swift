import SwiftUI

// MARK: - Flow Layout

/// A layout that arranges views in a row, wrapping to the next line as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    /// Between lines; nil uses `spacing`
    var rowSpacing: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = wrapWidth(for: proposal, sizes: ideal)
        let result = computeLayout(maxWidth: width, sizes: measure(subviews, ideal: ideal, maxWidth: width))
        // Never claim more width than we were offered. Reporting the full
        // single-line width lets an enclosing VStack adopt it, after which
        // nothing wraps and every sibling overflows with us.
        return CGSize(width: min(result.size.width, width), height: result.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        // Wrap against the width actually granted, not the proposal.
        let result = computeLayout(maxWidth: bounds.width, sizes: measure(subviews, ideal: ideal, maxWidth: bounds.width))

        for (index, position) in result.positions.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                proposal: ProposedViewSize(result.sizes[index])
            )
        }
    }

    /// Each item's size: its ideal size, unless that's wider than the row, in
    /// which case it's measured at the row's width so its own text wraps
    /// instead of running off the screen (long handles at large text sizes).
    private func measure(_ subviews: Subviews, ideal: [CGSize], maxWidth: CGFloat) -> [CGSize] {
        zip(subviews, ideal).map { subview, size in
            size.width > maxWidth
                ? subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                : size
        }
    }

    /// The width to wrap against.
    ///
    /// SwiftUI measures with an unspecified width during its ideal-size pass.
    /// Treating that as infinite lays everything on one line and reports a
    /// runaway ideal width, so fall back to the widest single item instead -
    /// the narrowest width at which this layout can still fit its content.
    private func wrapWidth(for proposal: ProposedViewSize, sizes: [CGSize]) -> CGFloat {
        if let width = proposal.width, width > 0, width.isFinite {
            return width
        }
        return sizes.map(\.width).max() ?? 0
    }

    private func computeLayout(
        maxWidth: CGFloat,
        sizes: [CGSize]
    ) -> (size: CGSize, positions: [CGPoint], sizes: [CGSize]) {
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for size in sizes {
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + (rowSpacing ?? spacing)
                lineHeight = 0
            }

            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            usedWidth = max(usedWidth, currentX - spacing)
        }

        return (
            size: CGSize(width: usedWidth, height: currentY + lineHeight),
            positions: positions,
            sizes: sizes
        )
    }
}

/// Short facts about one thing, like a game's developer and year, set apart by a gap as on the web.
/// The caller sets the font and color.
struct Facts: View {
    let facts: [String?]

    var body: some View {
        let shown = facts.compactMap { $0 }.filter { !$0.isEmpty }
        if !shown.isEmpty {
            FlowLayout(spacing: 12, rowSpacing: 2) {
                ForEach(shown.indices, id: \.self) { Text(shown[$0]) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(shown.joined(separator: ", "))
        }
    }
}
