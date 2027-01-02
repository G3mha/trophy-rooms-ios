import SwiftUI

// iPhone Duo keeps the tab bar, the nav buttons and the clock in a column at
// the side. Everywhere else `toolbarVerticalEdge` is nil and these do nothing.
extension View {
    /// For a page in a row of pages: the next one would show behind the
    /// column's buttons, so a page fades as it leaves.
    @ViewBuilder func fadesBehindSideBar() -> some View {
        if #available(iOS 27.1, *) {
            modifier(PageFade())
        } else {
            self
        }
    }

    /// For a row that scrolls sideways: it fades out before the column
    /// instead of running under the clock.
    @ViewBuilder func fadesBeforeSideBar() -> some View {
        if #available(iOS 27.1, *) {
            modifier(RowFade())
        } else {
            self
        }
    }
}

@available(iOS 27.1, *)
private struct PageFade: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var bar

    func body(content: Content) -> some View {
        content.scrollTransition(.interactive) { [bar] page, phase in
            page.opacity(bar == nil || phase.isIdentity ? 1 : 0)
        }
    }
}

@available(iOS 27.1, *)
private struct RowFade: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var bar

    func body(content: Content) -> some View {
        content.mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: bar == .leading ? 24 : 0)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: bar == .trailing ? 24 : 0)
            }
        }
    }
}
