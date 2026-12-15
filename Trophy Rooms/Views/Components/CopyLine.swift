import SwiftUI

/// A copy as collectors write it, the same as the web's CopyLine: "CIB · Good", or a loose copy's
/// medium icon, "[disc] Good". VoiceOver hears it in words: "Loose disc, Good". The caller sets
/// the font and color.
struct CopyLine: View {
    let copy: Copy
    /// Shown when the copy records nothing, like "Copy 2"
    var fallback: String?

    var body: some View {
        let completeness = copy.completeness
        let shown = [completeness.text, copy.condition?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        if completeness.loose || !shown.isEmpty {
            HStack(spacing: 4) {
                if completeness.loose {
                    Image(systemName: copy.product?.mediumSymbol ?? "opticaldisc")
                }
                if !shown.isEmpty {
                    Text(shown)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(copy.spokenSummary)
        } else if let fallback {
            Text(fallback)
        }
    }
}

/// A copy's shorthand as a tag on its cover's bottom-left corner: "CIB", "Boxed", "Sealed", or a
/// loose copy's medium icon. The condition stays as text under the title. A plain dark fill with a
/// hairline, so it reads on any art without glass.
struct CopyTag: View {
    let copy: Copy

    var body: some View {
        let completeness = copy.completeness
        if completeness.loose || !completeness.text.isEmpty {
            let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
            HStack(spacing: 3) {
                if completeness.loose {
                    Image(systemName: copy.product?.mediumSymbol ?? "opticaldisc")
                }
                if !completeness.text.isEmpty {
                    Text(completeness.text)
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Theme.bg.opacity(0.85), in: shape)
            .overlay(shape.strokeBorder(Theme.lineStrong, lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(completeness.spoken)
        }
    }
}
