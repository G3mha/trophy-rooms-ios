import SwiftUI

struct ProgressBar: View {
    let progress: Float
    var height: CGFloat = 4
    var backgroundColor: Color = Color.white.opacity(0.08)
    var foregroundColor: Color = Theme.text
    /// What the bar is measuring, for VoiceOver. Without it the bar is a
    /// purely visual element and the completion it represents is unreadable.
    var label: String = "Progress"

    private var clamped: Float { min(max(progress, 0), 1) }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(backgroundColor)

                Rectangle()
                    .fill(foregroundColor)
                    .frame(width: geometry.size.width * CGFloat(clamped))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((clamped * 100).rounded()))%")
    }
}

#Preview {
    VStack(spacing: 20) {
        ProgressBar(progress: 0)
        ProgressBar(progress: 0.25)
        ProgressBar(progress: 1.0)
    }
    .padding()
    .background(Theme.bg)
}
