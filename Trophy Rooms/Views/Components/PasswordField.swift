import SwiftUI

/// A password with an eye that shows what's typed, so nobody has to type it twice
struct PasswordField: View {
    let title: String
    @Binding var text: String
    var contentType: UITextContentType = .password

    private enum Field { case hidden, shown }

    @State private var isShown = false
    @FocusState private var focus: Field?

    var body: some View {
        HStack(spacing: 10) {
            // Both stay in place so the eye can hand the keyboard over. Swapping them would close it.
            ZStack {
                SecureField(title, text: $text)
                    .textContentType(isShown ? nil : contentType)
                    .focused($focus, equals: .hidden)
                    .opacity(isShown ? 0 : 1)
                    .accessibilityHidden(isShown)
                TextField(title, text: $text)
                    .textContentType(isShown ? contentType : nil)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .shown)
                    .opacity(isShown ? 1 : 0)
                    .accessibilityHidden(!isShown)
            }
            // Focus set from outside lands on the first field, which may be the one out of sight
            .onChange(of: focus) { focusVisibleField() }

            Button {
                isShown.toggle()
                focusVisibleField()
            } label: {
                Image(systemName: isShown ? "eye.slash" : "eye")
                    .foregroundStyle(Theme.text2)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isShown ? "Hide password" : "Show password")
        }
    }

    private func focusVisibleField() {
        if focus != nil { focus = isShown ? .shown : .hidden }
    }
}
