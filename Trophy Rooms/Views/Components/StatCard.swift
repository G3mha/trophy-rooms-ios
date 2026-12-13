import SwiftUI

/// A big number in the display font over its label, as the Trophy Room and
/// profiles draw theirs. `icon` and `color` are kept so callers compile, and
/// are ignored.
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.display(28, relativeTo: .title).monospacedDigit())
                .foregroundStyle(Theme.text)
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.text3)
        }
        .frame(minWidth: 64, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
