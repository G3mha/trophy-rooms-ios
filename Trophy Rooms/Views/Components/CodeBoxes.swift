import SwiftUI

/// An emailed code, one box per digit, over an invisible field so system one-time-code autofill and
/// the number pad both work. `onComplete` runs when the last digit lands.
struct CodeBoxes: View {
    @Binding var code: String
    let onComplete: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            TextField("Code", text: $code, prompt: Text(verbatim: ""))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                // Clear text and caret rather than near-zero opacity: the
                // Mail code suggestion wouldn't fill a near-invisible field
                .foregroundStyle(.clear)
                .tint(.clear)
                .onChange(of: code) {
                    code = String(code.filter(\.isNumber).prefix(AuthManager.emailCodeLength))
                    if code.count == AuthManager.emailCodeLength { onComplete() }
                }

            HStack(spacing: 8) {
                ForEach(0..<AuthManager.emailCodeLength, id: \.self) { index in
                    let digits = Array(code)
                    let isCursor = index == code.count && isFocused

                    Text(index < digits.count ? String(digits[index]) : " ")
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.text)
                        // Shrinks below 44 so every box fits a narrow phone
                        .frame(maxWidth: 44)
                        .frame(height: 54)
                        .background(
                            Theme.surface,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    isCursor ? Theme.text : Theme.lineStrong,
                                    lineWidth: isCursor ? 2 : 1
                                )
                        )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { isFocused = true }
            // VoiceOver reads the field itself
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .onAppear { isFocused = true }
    }
}
