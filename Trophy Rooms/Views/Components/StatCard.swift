import SwiftUI

/// A big number in the display font over its label. `color` is kept so
/// callers compile, and is ignored.
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
                .accessibilityHidden(true)
            Text(value)
                .font(Theme.display(28, relativeTo: .title).monospacedDigit())
                .foregroundStyle(Theme.text)
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.text3)
        }
        .frame(minWidth: 64, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
