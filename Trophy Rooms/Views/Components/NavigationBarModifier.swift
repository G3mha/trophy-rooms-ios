import SwiftUI

extension View {
    /// A screen's title: inline on every screen, in the display font `TrophyRoomsApp` sets on
    /// every bar. Apple draws the bar, and `RootView` asks every scroll view for the soft top edge.
    func screenTitle(_ titleKey: LocalizedStringKey) -> some View {
        navigationTitle(titleKey).navigationBarTitleDisplayMode(.inline)
    }

    /// A title from data, like a game's name, shown as it is
    @_disfavoredOverload
    func screenTitle<S: StringProtocol>(_ title: S) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

/// The width of one bar button's slot, and its height: a 44pt tap target
let barSlot: CGFloat = 44

/// A nav bar icon in the tab picker's style, the model for every bar button: one size, in a
/// `barSlot`-wide slot. A group of them goes in `BarButtons`, so any number spaces evenly.
extension View {
    func barIcon() -> some View {
        font(.system(size: 15, weight: .semibold))
            .frame(width: barSlot, height: barSlot)
            .contentShape(Rectangle())
    }
}

extension View {
    /// The lighter circle behind a selected bar icon, like the tab bar's selection: the tab
    /// picker's selected tab, or the filter button while a filter is on. A plain fill on the bar's
    /// glass, inset in the slot, that fades in and out.
    func barSelection(_ isSelected: Bool) -> some View {
        background {
            Circle()
                .fill(Theme.lineStrong)
                .frame(width: 36, height: 36)
                .opacity(isSelected ? 1 : 0)
        }
    }
}

/// Several nav bar buttons in one toolbar item, so they share one glass capsule with nothing
/// between their 44pt slots, as the tab picker's icons do. iOS's own spacing between separate
/// items doesn't match it.
struct BarButtons<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) { content }
    }
}

/// A tab's root screen: its title, then one trailing group with the screen's own buttons, Share
/// and the account button (or Sign in when signed out)
struct NavigationBarModifier<Trailing: View>: ViewModifier {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var adminViewModel: AdminViewModel
    let title: String
    var showAuthBinding: Binding<Bool>?
    var shareURL: URL?
    let trailing: Trailing
    @State private var showShareSheet = false
    @State private var showUserMenu = false

    func body(content: Content) -> some View {
        content
            .screenTitle(title)
            .toolbar {
                if authManager.isSignedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        BarButtons {
                            trailing
                            if shareURL != nil {
                                Button {
                                    showShareSheet = true
                                } label: {
                                    Image(systemName: "square.and.arrow.up").barIcon()
                                }
                                .accessibilityLabel("Share")
                            }
                            Button {
                                showUserMenu = true
                            } label: {
                                ProfileAvatar(
                                    url: adminViewModel.currentUser?.avatarUrl,
                                    name: adminViewModel.currentUser?.name,
                                    userId: adminViewModel.currentUser?.id ?? "",
                                    size: 30
                                )
                                .barIcon()
                            }
                            .accessibilityLabel("Account")
                        }
                    }
                } else if let binding = showAuthBinding {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Sign in") {
                            binding.wrappedValue = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showShareSheet) {
                if let url = shareURL {
                    ShareSheet(items: [url])
                }
            }
            .sheet(isPresented: $showUserMenu) {
                UserMenuSheet()
            }
    }
}

// User menu sheet
struct UserMenuSheet: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var adminViewModel: AdminViewModel
    @EnvironmentObject private var adminPresentationContext: AdminPresentationContext
    @State private var isSigningOut = false
    @State private var isDeletingAccount = false
    @State private var showDeleteConfirmation = false
    @State private var deleteErrorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Group {
                    // Profile header section
                    Section {
                        if authManager.isSignedIn {
                            VStack(spacing: 16) {
                                ProfileAvatar(
                                    url: adminViewModel.currentUser?.avatarUrl,
                                    name: adminViewModel.currentUser?.name,
                                    userId: adminViewModel.currentUser?.id ?? "",
                                    size: 80
                                )

                                VStack(spacing: 4) {
                                    if let name = adminViewModel.currentUser?.name {
                                        Text(name)
                                            .font(Theme.display(22, relativeTo: .title2))
                                            .foregroundStyle(Theme.text)
                                    }

                                    Text(authManager.userEmail ?? "")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.text2)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .listRowBackground(Color.clear)
                        }
                    }

                    Section {
                        NavigationLink {
                            EditProfileView()
                        } label: {
                            Label("Edit profile", systemImage: "person.crop.circle")
                        }
                        NavigationLink {
                            AccountView()
                        } label: {
                            Label("Account settings", systemImage: "gearshape")
                        }
                    }

                    // Admin section
                    if adminViewModel.canAccessAdmin {
                        Section {
                            Button {
                                adminPresentationContext.presentDashboard()
                                dismiss()
                            } label: {
                                Label {
                                    Text("Admin dashboard")
                                } icon: {
                                    Image(systemName: "gearshape.2.fill")
                                        .foregroundStyle(Theme.text2)
                                }
                            }
                        }
                    }

                    // Sign out section
                    Section {
                        Button(role: .destructive) {
                            Task {
                                await signOut()
                            }
                        } label: {
                            HStack {
                                Spacer()
                                if isSigningOut {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle())
                                } else {
                                    Text("Sign out")
                                }
                                Spacer()
                            }
                        }
                        .disabled(isSigningOut || isDeletingAccount)
                    }

                    // Account deletion (App Store guideline 5.1.1 requires in-app deletion)
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            HStack {
                                Spacer()
                                if isDeletingAccount {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle())
                                } else {
                                    Text("Delete account")
                                }
                                Spacer()
                            }
                        }
                        .disabled(isSigningOut || isDeletingAccount)
                    } footer: {
                        if let deleteErrorMessage {
                            Text(deleteErrorMessage)
                                .foregroundStyle(Theme.destructive)
                        } else {
                            Text("Deletes everything you’ve tracked: library, collection, trophies, play journal, buylist, sell list, blocks, and any achievement sets you made. Products you added stay in the catalog without your name, and their box photos are deleted. Reports you’ve filed stay, without your name. Your sign-in and shared profile (name, picture, bio and handles) are deleted too, unless you also use Shiny Radar. Then they stay so you can keep using it.")
                        }
                    }
                }
                .listRowBackground(Theme.surface)
                .listRowSeparatorTint(Theme.line)
            }
            .alert("Delete account?", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete everything", role: .destructive) {
                    Task {
                        await deleteAccount()
                    }
                }
            } message: {
                Text("This deletes your Trophy Rooms data for good, and you’ll be signed out. If you also use Shiny Radar, your sign-in and shared profile stay so you can keep using it.")
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .screenTitle("Account")
            // A link on a screen pushed from here (View profile, a game) opens like it does on a tab
            .routeDestinations()
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func signOut() async {
        isSigningOut = true
        await authManager.signOut()
        dismiss()
        isSigningOut = false
    }

    private func deleteAccount() async {
        isDeletingAccount = true
        deleteErrorMessage = nil

        let mutation = """
        mutation DeleteMyAccount {
            deleteMyAccount {
                success
                error {
                    message
                }
            }
        }
        """

        do {
            let response: DeleteMyAccountResponse = try await NetworkService.shared.fetch(query: mutation)
            if response.deleteMyAccount.success {
                // Backend removed both app data and the auth identity;
                // drop the local session and close the sheet
                await authManager.signOut()
                dismiss()
            } else {
                deleteErrorMessage = response.deleteMyAccount.error?.message ?? "Couldn’t delete your account. Try again in a moment."
            }
        } catch {
            deleteErrorMessage = error.localizedDescription
        }

        isDeletingAccount = false
    }
}

private struct DeleteMyAccountResponse: Decodable {
    let deleteMyAccount: DeleteMyAccountResult

    struct DeleteMyAccountResult: Decodable {
        let success: Bool
        let error: MutationError?
    }

    struct MutationError: Decodable {
        let message: String
    }
}

extension View {
    func navigationBar(title: String, showAuth: Binding<Bool>? = nil, shareURL: URL? = nil) -> some View {
        modifier(NavigationBarModifier(title: title, showAuthBinding: showAuth, shareURL: shareURL, trailing: EmptyView()))
    }

    /// `trailing` is the screen's own bar buttons (labels with `barIcon()`), shown before Share
    /// and the account button in the same group. They only show when signed in.
    func navigationBar<Trailing: View>(
        title: String,
        showAuth: Binding<Bool>? = nil,
        shareURL: URL? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(NavigationBarModifier(title: title, showAuthBinding: showAuth, shareURL: shareURL, trailing: trailing()))
    }
}
