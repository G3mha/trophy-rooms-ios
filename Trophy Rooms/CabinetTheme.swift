import SwiftUI

/// Shim: the old trophy cabinet names, pointed at the redesign's `Theme`
/// tokens so every screen picks up the new palette at once. New code uses
/// `Theme` directly. This gets deleted once the catalog port no longer uses it
/// (spec: docs/superpowers/specs/2026-12-11-ios-redesign-design.md, phase 5).
enum Cabinet {
    // MARK: - Palette

    static let walnut = Theme.bg
    static let walnutDeep = Theme.bg
    static let ink = Theme.bg
    static let bone = Theme.text
    static let brass = Theme.text
    static let brassDeep = Theme.text3
    static let brassLight = Theme.text
    static let crimson = Theme.destructive
    /// Was the offset title shadow; clear so those shadows disappear
    static let shadowRed = Color.clear

    // MARK: - Semantic tints
    //
    // Categories are never colored in the new look: every tint is text2,
    // alert included (the owner ruled on 2026-12-11 that high priority, fair
    // condition and the like stay gray too).
    enum Tint {
        static let neutral = Theme.text2
        static let info = Theme.text2
        static let violet = Theme.text2
        static let amber = Theme.text2
        static let positive = Theme.text2
        static let alert = Theme.text2
        static let warm = Theme.text2
        static let muted = Theme.text2
    }

    // MARK: - Foreground on a tinted fill

    /// The ink to draw on top of `fill`: bg on light fills, text on dark ones,
    /// lifted to WCAG AA if the better of the two still falls short.
    static func inkOn(_ fill: Color) -> Color {
        fill.legibleForeground(preferring: [ink, bone])
    }

    // MARK: - Surfaces

    static let canvas = Theme.bg
    static let card = Theme.surface
    /// Was the warm cabinet glow; clear so the glows disappear
    static let amber = Color.clear

    // MARK: - Typography

    /// The display font (Archivo Expanded)
    static func display(_ size: CGFloat) -> Font {
        Theme.display(size)
    }
}

// MARK: - Canvas backdrop

/// Shim: the plain screen background. New code uses `.background(Theme.bg)`.
struct CabinetCanvas: View {
    var body: some View {
        Theme.bg.ignoresSafeArea()
    }
}

extension View {
    /// Applies the screen background (`Theme.bg`) behind a screen's content.
    ///
    /// Note: a background sizes to its host, so content that does not fill the
    /// screen leaves the rest black. Views used as a whole-screen state (see
    /// `CabinetLoadingView`) fill themselves rather than forcing a fill here -
    /// forcing it globally breaks layout for hosts inside scroll views.
    func cabinetCanvas() -> some View {
        background(CabinetCanvas())
    }
}
