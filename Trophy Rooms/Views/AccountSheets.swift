import Supabase
import SwiftUI

/// Changes the account's email, or adds one to an account that has none (Steam shares no email)
struct ChangeEmailSheet: View {
    let hasEmail: Bool

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var error: String?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        AccountSheet(
            title: hasEmail ? "Change email" : "Add email",
            note: hasEmail
                ? "We’ll send a link to your old and new addresses. Open both to make the change."
                : "We’ll send a link to this address. Open it to confirm.",
            error: error,
            canSave: !trimmedEmail.isEmpty,
            isSaving: isSaving,
            save: save
        ) {
            TextField(hasEmail ? "New email" : "Email", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isFocused)
                .onAppear { isFocused = true }
        }
    }

    private func save() async {
        isSaving = true
        error = nil
        do {
            try await authManager.changeEmail(to: trimmedEmail)
            Haptics.success()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
        isSaving = false
    }
}

/// Changes the password. Once the sign-in is over a day old, Supabase also wants a code it emails.
struct ChangePasswordSheet: View {
    let email: String
    let onSaved: () -> Void

    private static let minLength = 8

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    // Set while Supabase wants the emailed code
    @State private var codePrompt: String?
    @State private var code = ""
    @State private var error: String?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool

    var body: some View {
        AccountSheet(
            title: codePrompt == nil ? "Change password" : "Confirm it’s you",
            // The code step says both above its boxes
            note: codePrompt == nil ? "At least \(Self.minLength) characters." : nil,
            error: codePrompt == nil ? error : nil,
            canSave: codePrompt == nil ? !password.isEmpty : code.count == AuthManager.emailCodeLength,
            isSaving: isSaving,
            height: codePrompt == nil ? 190 : 250,
            save: submit
        ) {
            if let codePrompt {
                VStack(spacing: 16) {
                    Text(error ?? codePrompt)
                        .font(.subheadline)
                        .foregroundStyle(error == nil ? Theme.text2 : Theme.destructive)
                        .multilineTextAlignment(.center)
                    CodeBoxes(code: $code) { Task { await submit() } }
                    Button("Resend code") { Task { await sendCode(resend: true) } }
                        .buttonStyle(.ghost)
                        .disabled(isSaving)
                }
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                .listRowBackground(Color.clear)
            } else {
                PasswordField(title: "New password", text: $password, contentType: .newPassword)
                    .focused($isFocused)
                    .onAppear { isFocused = true }
                    // The eye's own 44pt already gives the row its height
                    .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 8))
            }
        }
    }

    private func submit() async {
        // Autofill can fire the code boxes twice
        guard !isSaving else { return }
        error = nil
        guard password.count >= Self.minLength else {
            error = "Use at least \(Self.minLength) characters."
            return
        }
        isSaving = true
        do {
            try await authManager.changePassword(to: password, nonce: codePrompt == nil ? nil : code)
            Haptics.success()
            onSaved()
            dismiss()
        } catch let error as AuthError where error.errorCode == .reauthenticationNeeded {
            await sendCode(resend: false)
        } catch {
            // Supabase says "Nonce has expired or is invalid" for a wrong code
            self.error = (error as? AuthError)?.errorCode == .reauthenticationNotValid
                ? "That code is wrong or expired. Try again, or resend it."
                : error.localizedDescription
            code = ""
        }
        isSaving = false
    }

    private func sendCode(resend: Bool) async {
        error = nil
        code = ""
        do {
            try await authManager.sendReauthenticationCode()
            codePrompt = resend
                ? "We sent a new code to \(email)."
                : "Enter the code we emailed to \(email)."
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// The frame both share: the fields, then what went wrong or a note, between Cancel and Save
private struct AccountSheet<Fields: View>: View {
    let title: String
    let note: String?
    let error: String?
    let canSave: Bool
    let isSaving: Bool
    // Just tall enough for the fields, so the sheet sits on top of the keyboard
    var height: CGFloat = 190
    let save: () async -> Void
    @ViewBuilder let fields: Fields

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric private var textScale: CGFloat = 1

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        fields
                    } footer: {
                        if let message = error ?? note {
                            Text(message).foregroundStyle(error == nil ? Theme.text2 : Theme.destructive)
                        }
                    }
                }
                .themedGroupedRows()
            }
            .listStyle(.insetGrouped)
            .themedGroupedList()
            .contentMargins(.top, 8, for: .scrollContent)
            .onSubmit { if canSave, !isSaving { Task { await save() } } }
            .screenTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save", systemImage: "checkmark") { Task { await save() } }
                            .disabled(!canSave)
                    }
                }
            }
        }
        .presentationDetents([.height(height * textScale)])
        .interactiveDismissDisabled(isSaving)
    }
}
