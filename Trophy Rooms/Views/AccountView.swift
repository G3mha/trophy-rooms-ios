import SwiftUI
import AuthenticationServices
import Supabase
import PostHog

/// Email, password, connected accounts (sign-in methods, and the game
/// platforms that sync) and blocked people; the iOS side of the web /account
/// page
struct AccountView: View {
    // Raw provider names: supabase-swift 2.x has no case for custom:steam
    private static let providers: [(provider: String, label: String)] = [
        (Provider.google.rawValue, "Google"),
        (Provider.apple.rawValue, "Apple"),
        (AuthManager.steamProvider, "Steam"),
        (AuthManager.xboxProvider, "Xbox"),
        (Provider.discord.rawValue, "Discord"),
    ]
    private static let minPasswordLength = 8

    private static let syncTimesQuery = """
    query MySyncTimes {
      me { id steamSyncedAt xboxSyncedAt playStationSyncedAt playStationOnlineId retroAchievementsSyncedAt retroAchievementsUsername }
    }
    """
    private struct SyncTimes: Decodable {
        let steamSyncedAt: String?
        let xboxSyncedAt: String?
        let playStationSyncedAt: String?
        let playStationOnlineId: String?
        let retroAchievementsSyncedAt: String?
        let retroAchievementsUsername: String?
    }

    /// The sync screen a row's Sync button opens
    private enum SyncTarget: String, Identifiable {
        case steam, xbox, playStation, retroAchievements
        var id: String { rawValue }
    }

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
    // Nil until it loads, or if it fails: the rows just leave the dates out
    @State private var syncTimes: SyncTimes?
    @State private var syncing: SyncTarget?
    @State private var unlinking = false
    @State private var unlinkingRetroAchievements = false
    @State private var sharingUsage = !PostHogSDK.shared.isOptOut()
    /// Opens scrolled to Connected accounts, where every platform syncs (the library's Sync games button)
    private let showSyncs: Bool

    init(showSyncs: Bool = false) {
        self.showSyncs = showSyncs
    }

    var body: some View {
        Group {
            if let user {
                ScrollViewReader { proxy in
                    form(for: user)
                        .onAppear { if showSyncs { proxy.scrollTo(Self.connectedAccounts, anchor: .top) } }
                }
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
        .screenTitle("Account settings")
        .task { await loadUser() }
        // Again on return from a sync screen, which may have just synced or linked
        .onAppear { Task { await loadSyncTimes() } }
        .navigationDestination(item: $syncing) { target in
            switch target {
            case .steam: SteamSyncView()
            case .xbox: XboxSyncView()
            case .playStation: PlayStationSyncView()
            case .retroAchievements: RetroAchievementsSyncView()
            }
        }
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
                        let target = Self.syncTarget(for: provider)
                        HStack(spacing: 12) {
                            ProviderLogo(provider: provider)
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
                                if identity != nil, let lastSync = lastSync(for: target) {
                                    Text("Last synced \(lastSync)")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.text3)
                                }
                            }
                            Spacer()
                            if identity != nil, let target, busyProvider != provider {
                                Button("Sync") { syncing = target }
                            }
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
                    playStationRow
                    retroAchievementsRow
                } header: {
                    SectionLabel("Connected accounts")
                } footer: {
                    if let providerError {
                        Text(providerError).foregroundStyle(Theme.destructive)
                    } else {
                        Text("Your email, password and the accounts you sign in with work in Shiny Radar too.")
                    }
                }
                .id(Self.connectedAccounts)

                Section {
                    Toggle("Share how I use Trophy Rooms", isOn: $sharingUsage)
                        .onChange(of: sharingUsage) { _, sharing in
                            if sharing { PostHogSDK.shared.optIn() } else { PostHogSDK.shared.optOut() }
                        }
                } header: {
                    SectionLabel("Usage data")
                } footer: {
                    Text("The screens and features you use go to PostHog so we can see what to improve. This setting applies to this device.")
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

    private static let connectedAccounts = "connected-accounts"

    private var trimmedEmail: String {
        newEmail.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Actions

    /// Not a way to sign in: Sony only offers that to partners, so the account
    /// is linked with an About Me code on the PlayStation sync screen
    private var playStationRow: some View {
        let onlineId = syncTimes?.playStationOnlineId
        return HStack(spacing: 12) {
            ProviderLogo(provider: "playstation")
            VStack(alignment: .leading, spacing: 2) {
                Text("PlayStation")
                if let onlineId {
                    Text(onlineId)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                    if let lastSync = lastSync(for: .playStation) {
                        Text("Last synced \(lastSync)")
                            .font(.footnote)
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
            Spacer()
            if onlineId != nil {
                Button("Sync") { syncing = .playStation }
                if unlinking {
                    ProgressView()
                } else {
                    Button("Unlink") { Task { await unlinkPlayStation() } }
                }
            } else {
                Button("Link") { syncing = .playStation }
            }
        }
        .buttonStyle(.secondary)
    }

    /// Not a way to sign in either: RetroAchievements has no sign-in for other
    /// apps, so the account is linked with a Motto code on its sync screen
    private var retroAchievementsRow: some View {
        let username = syncTimes?.retroAchievementsUsername
        return HStack(spacing: 12) {
            ProviderLogo(provider: "retroachievements")
            VStack(alignment: .leading, spacing: 2) {
                Text("RetroAchievements")
                if let username {
                    Text(username)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                    if let lastSync = lastSync(for: .retroAchievements) {
                        Text("Last synced \(lastSync)")
                            .font(.footnote)
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
            Spacer()
            if username != nil {
                Button("Sync") { syncing = .retroAchievements }
                if unlinkingRetroAchievements {
                    ProgressView()
                } else {
                    Button("Unlink") { Task { await unlinkRetroAchievements() } }
                }
            } else {
                Button("Link") { syncing = .retroAchievements }
            }
        }
        .buttonStyle(.secondary)
    }

    private static func syncTarget(for provider: String) -> SyncTarget? {
        switch provider {
        case AuthManager.steamProvider: .steam
        case AuthManager.xboxProvider: .xbox
        default: nil
        }
    }

    private func lastSync(for target: SyncTarget?) -> String? {
        let date: String? = switch target {
        case .steam: syncTimes?.steamSyncedAt
        case .xbox: syncTimes?.xboxSyncedAt
        case .playStation: syncTimes?.playStationSyncedAt
        case .retroAchievements: syncTimes?.retroAchievementsSyncedAt
        case nil: nil
        }
        return date.flatMap { DateFormatting.relative($0) }
    }

    private func loadSyncTimes() async {
        let response: [String: SyncTimes]? = try? await NetworkService.shared.fetch(query: Self.syncTimesQuery)
        syncTimes = response?["me"]
    }

    /// Imported runs and ticks stay
    private func unlinkPlayStation() async {
        unlinking = true
        providerError = nil
        do {
            let response: [String: PlayStationLinkAPI.Result] = try await NetworkService.shared.fetch(query: PlayStationLinkAPI.unlink)
            if response["unlinkPlayStation"]?.success != true {
                providerError = response["unlinkPlayStation"]?.error?.message ?? "Couldn’t unlink PlayStation. Try again in a moment."
            }
        } catch {
            providerError = error.localizedDescription
        }
        await loadSyncTimes()
        unlinking = false
    }

    /// Imported runs and ticks stay
    private func unlinkRetroAchievements() async {
        unlinkingRetroAchievements = true
        providerError = nil
        do {
            let response: [String: PlayStationLinkAPI.Result] = try await NetworkService.shared.fetch(query: RetroAchievementsLinkAPI.unlink)
            if response["unlinkRetroAchievements"]?.success != true {
                providerError = response["unlinkRetroAchievements"]?.error?.message ?? "Couldn’t unlink RetroAchievements. Try again in a moment."
            }
        } catch {
            providerError = error.localizedDescription
        }
        await loadSyncTimes()
        unlinkingRetroAchievements = false
    }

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
            case Provider.discord.rawValue: try await authManager.link(.discord, launch: launch)
            default: try await authManager.link(.google, launch: launch)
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

/// A connected account's mark: Google's own logo, Apple's SF Symbol, and the
/// game platforms' and Discord's logos, in their brand colors. Apple's and
/// Steam's are black, so they stay the text color.
private struct ProviderLogo: View {
    let provider: String

    var body: some View {
        Group {
            switch provider {
            case Provider.google.rawValue:
                GoogleLogo()
            case Provider.apple.rawValue:
                Image(systemName: "apple.logo").resizable().scaledToFit()
            case AuthManager.steamProvider:
                Image("SteamLogo").resizable()
            case AuthManager.xboxProvider:
                Image("XboxLogo").resizable()
            case Provider.discord.rawValue:
                Image("DiscordLogo").resizable()
            case "retroachievements":
                Image("RetroAchievementsLogo").resizable()
            default:
                Image("PlayStationLogo").resizable()
            }
        }
        .frame(width: 20, height: 20)
        .foregroundStyle(color)
        .accessibilityHidden(true)
    }

    private var color: Color {
        switch provider {
        case AuthManager.xboxProvider: Color(red: 0x10 / 255, green: 0x7c / 255, blue: 0x10 / 255) // #107c10
        case Provider.discord.rawValue: Color(red: 0x58 / 255, green: 0x65 / 255, blue: 0xf2 / 255) // #5865f2
        case "playstation": Color(red: 0x00 / 255, green: 0x70 / 255, blue: 0xd1 / 255) // #0070d1
        case "retroachievements": Color(red: 0x10 / 255, green: 0x65 / 255, blue: 0xdf / 255) // #1065df
        default: Theme.text
        }
    }
}
