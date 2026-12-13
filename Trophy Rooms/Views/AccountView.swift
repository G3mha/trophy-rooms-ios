import SwiftUI
import AuthenticationServices
import Supabase

/// Email, password and linked sign-in methods; the iOS side of the web
/// /account page
struct AccountView: View {
    // Raw provider names: supabase-swift 2.x has no case for custom:steam
    private static let providers: [(provider: String, label: String)] = [
        (Provider.google.rawValue, "Google"),
        (Provider.apple.rawValue, "Apple"),
        (AuthManager.steamProvider, "Steam"),
        (AuthManager.xboxProvider, "Xbox"),
    ]
    private static let minPasswordLength = 8

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    // Fetched from the server (not the session) so identities and a pending
    // email change are current after linking, unlinking, or confirming
    @State private var user: User?
    @State private var loadError: String?

    @State private var newEmail = ""
    @State private var emailError: String?
    @State private var savingEmail = false

    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var passwordError: String?
    @State private var passwordSaved = false
    @State private var savingPassword = false
    // Set while Supabase wants an emailed code (sign-in over 24 hours old)
    @State private var codePrompt: String?
    @State private var code = ""

    @State private var providerError: String?
    @State private var busyProvider: String?

    var body: some View {
        Group {
            if let user {
                form(for: user)
            } else if let loadError {
                ErrorStateView(loadError) {
                    // Clearing the error shows the skeleton while it retries
                    self.loadError = nil
                    Task { await loadUser() }
                }
            } else {
                CabinetLoadingView("Loading account")
            }
        }
        .background(Theme.bg)
        .navigationTitle("Account settings")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadUser() }
        // Linking, email changes, and confirmation deep links all end in an
        // auth event, so one reload path covers them
        .onReceive(NotificationCenter.default.publisher(for: .init("AuthUserDidChange"))) { _ in
            Task { await loadUser() }
        }
    }

    private func form(for user: User) -> some View {
        let identities = user.identities ?? []
        // Steam accounts have no email; password sign-in needs one
        let hasEmail = !(user.email ?? "").isEmpty

        return List {
            Group {
                Section {
                    Text(hasEmail ? user.email ?? "" : "None")
                        .foregroundStyle(hasEmail ? Theme.text : Theme.text2)
                    TextField(hasEmail ? "New email" : "Email", text: $newEmail)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(savingEmail)
                    Button {
                        Task { await changeEmail() }
                    } label: {
                        if savingEmail { ProgressView() } else { Text(hasEmail ? "Change email" : "Add email") }
                    }
                    .disabled(savingEmail || trimmedEmail.isEmpty)
                } header: {
                    SectionLabel("Email")
                } footer: {
                    if let emailError {
                        Text(emailError).foregroundStyle(Theme.destructive)
                    } else if let pending = user.newEmail {
                        Text(hasEmail
                            ? "Waiting for confirmation to switch to \(pending). Open the links sent to both addresses."
                            : "Waiting for confirmation of \(pending). Open the link sent to that address.")
                    }
                }

                if hasEmail {
                    Section {
                        if codePrompt != nil {
                            TextField("Code", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .disabled(savingPassword)
                                .onChange(of: code) {
                                    code = String(code.filter(\.isNumber).prefix(AuthManager.emailCodeLength))
                                    if code.count == AuthManager.emailCodeLength {
                                        Task { await savePassword(nonce: code) }
                                    }
                                }
                            Button {
                                Task { await savePassword(nonce: code) }
                            } label: {
                                if savingPassword { ProgressView() } else { Text("Confirm") }
                            }
                            .disabled(savingPassword || code.count < AuthManager.emailCodeLength)
                            Button("Resend code") {
                                Task { await sendCode(resend: true) }
                            }
                            .disabled(savingPassword)
                            Button("Cancel") {
                                codePrompt = nil
                                code = ""
                                passwordError = nil
                            }
                            .disabled(savingPassword)
                        } else {
                            SecureField("New password", text: $password)
                                .textContentType(.newPassword)
                                .disabled(savingPassword)
                            SecureField("Confirm new password", text: $confirmPassword)
                                .textContentType(.newPassword)
                                .disabled(savingPassword)
                            Button {
                                Task { await changePassword() }
                            } label: {
                                if savingPassword { ProgressView() } else { Text("Save password") }
                            }
                            .disabled(savingPassword || password.isEmpty || confirmPassword.isEmpty)
                        }
                    } header: {
                        SectionLabel("Password")
                    } footer: {
                        if let passwordError {
                            Text(passwordError).foregroundStyle(Theme.destructive)
                        } else if let codePrompt {
                            Text(codePrompt)
                        } else if passwordSaved {
                            Text("Password saved.")
                        } else {
                            Text("At least \(Self.minPasswordLength) characters.")
                        }
                    }
                }

                Section {
                    ForEach(Self.providers, id: \.label) { entry in
                        let provider = entry.provider
                        let identity = identities.first { $0.provider == provider }
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.label)
                                // Steam shares no email, so its row shows the Steam name instead
                                if let detail = identity?.identityData?["email"]?.stringValue
                                    ?? identity?.identityData?["preferred_username"]?.stringValue
                                    ?? identity?.identityData?["name"]?.stringValue {
                                    Text(detail)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.text2)
                                }
                            }
                            Spacer()
                            if busyProvider == provider {
                                ProgressView()
                            } else if let identity {
                                Button("Disconnect") {
                                    Task { await disconnect(identity) }
                                }
                                // Supabase refuses to remove the last way to sign in
                                .disabled(identities.count < 2 || busyProvider != nil)
                            } else {
                                Button("Connect") {
                                    Task { await connect(provider) }
                                }
                                .disabled(busyProvider != nil)
                            }
                        }
                        // Keeps the tap on the button instead of the whole row
                        .buttonStyle(.secondary)
                    }
                } header: {
                    SectionLabel("Sign-in methods")
                } footer: {
                    if let providerError {
                        Text(providerError).foregroundStyle(Theme.destructive)
                    }
                }

                Section {
                    NavigationLink("Blocked people") {
                        BlockedPeopleView()
                    }
                }
            }
            .themedGroupedRows()
        }
        .listStyle(.insetGrouped)
        .themedGroupedList()
    }

    private var trimmedEmail: String {
        newEmail.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Actions

    private func loadUser() async {
        do {
            user = try await authManager.currentUser()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func changeEmail() async {
        savingEmail = true
        emailError = nil
        do {
            try await authManager.changeEmail(to: trimmedEmail)
            newEmail = ""
            Haptics.success()
        } catch {
            emailError = error.localizedDescription
        }
        savingEmail = false
    }

    private func changePassword() async {
        passwordSaved = false
        guard password.count >= Self.minPasswordLength else {
            passwordError = "Use at least \(Self.minPasswordLength) characters."
            return
        }
        guard password == confirmPassword else {
            passwordError = "Passwords don’t match."
            return
        }
        await savePassword()
    }

    private func savePassword(nonce: String? = nil) async {
        // Autofill can fire the code field's auto-submit twice
        guard !savingPassword else { return }
        savingPassword = true
        passwordError = nil
        do {
            try await authManager.changePassword(to: password, nonce: nonce)
            password = ""
            confirmPassword = ""
            codePrompt = nil
            code = ""
            passwordSaved = true
            Haptics.success()
        } catch let error as AuthError where error.errorCode == .reauthenticationNeeded {
            await sendCode(resend: false)
        } catch {
            // A wrong or expired code comes back here with Supabase's message
            passwordError = error.localizedDescription
            code = ""
        }
        savingPassword = false
    }

    private func sendCode(resend: Bool) async {
        passwordError = nil
        code = ""
        let email = user?.email ?? "your email"
        do {
            try await authManager.sendReauthenticationCode()
            codePrompt = resend
                ? "We sent a new code to \(email)."
                : "Enter the code we emailed to \(email) to confirm it’s you."
        } catch {
            passwordError = error.localizedDescription
        }
    }

    private func connect(_ provider: String) async {
        busyProvider = provider
        providerError = nil
        do {
            let launch: (URL) async throws -> URL = { url in
                try await webAuthenticationSession.authenticate(
                    using: url,
                    callback: .customScheme(AuthManager.callbackURL.scheme ?? ""),
                    additionalHeaderFields: [:]
                )
            }
            switch provider {
            case Provider.apple.rawValue: try await authManager.linkApple()
            case AuthManager.steamProvider: try await authManager.linkSteam(launch: launch)
            case AuthManager.xboxProvider: try await authManager.linkXbox(launch: launch)
            default: try await authManager.linkGoogle(launch: launch)
            }
            Haptics.success()
        } catch let error as ASAuthorizationError where error.code == .canceled {
            // Dismissed the Apple sheet - not an error
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closed the provider's page - not an error
        } catch {
            providerError = error.localizedDescription
        }
        busyProvider = nil
    }

    private func disconnect(_ identity: UserIdentity) async {
        busyProvider = identity.provider
        providerError = nil
        do {
            try await authManager.unlink(identity)
            // Unlinking emits no auth event, so reload by hand
            await loadUser()
            Haptics.success()
        } catch {
            providerError = error.localizedDescription
        }
        busyProvider = nil
    }
}
