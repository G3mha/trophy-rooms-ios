import SwiftUI

struct NavigationBarModifier: ViewModifier {
    @EnvironmentObject private var authManager: AuthManager
    let title: String
    var showAuthBinding: Binding<Bool>?
    var shareURL: URL?
    @State private var showShareSheet = false
    @State private var showUserMenu = false

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if authManager.isSignedIn {
                    if shareURL != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showShareSheet = true
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .accessibilityLabel("Share")
                        }
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showUserMenu = true
                        } label: {
                            ProfileAvatar(
                                url: authManager.avatarURL,
                                name: authManager.displayName,
                                userId: authManager.userId ?? "",
                                size: 30
                            )
                        }
                        .accessibilityLabel("Account")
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
                                    url: authManager.avatarURL,
                                    name: authManager.displayName,
                                    userId: authManager.userId ?? "",
                                    size: 80
                                )

                                VStack(spacing: 4) {
                                    if let name = authManager.displayName {
                                        Text(name)
                                            .font(.title2)
                                            .fontWeight(.semibold)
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
                        NavigationLink {
                            SyncView()
                        } label: {
                            Label("Sync", systemImage: "arrow.triangle.2.circlepath")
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
                            Text("Deletes your sign-in and everything you’ve tracked: library, collection, trophies, play journal, buylist, sell list, blocks, profile and picture, and any achievement sets you made. Products you added stay in the catalog without your name, and their box photos are deleted. Reports you’ve filed stay, without your name.")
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
                Text("This permanently deletes your account, library, collection, trophies, play journal, buylist, sell list, blocks, profile and picture, and any achievement sets you made. Products you added stay in the catalog without your name, and their box photos are deleted. Reports you’ve filed stay, without your name. This can’t be undone.")
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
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
    func navigationBar(title: String) -> some View {
        modifier(NavigationBarModifier(title: title, showAuthBinding: nil, shareURL: nil))
    }

    func navigationBar(title: String, showAuth: Binding<Bool>) -> some View {
        modifier(NavigationBarModifier(title: title, showAuthBinding: showAuth, shareURL: nil))
    }

    func navigationBar(title: String, shareURL: URL?) -> some View {
        modifier(NavigationBarModifier(title: title, showAuthBinding: nil, shareURL: shareURL))
    }

    func navigationBar(title: String, showAuth: Binding<Bool>, shareURL: URL?) -> some View {
        modifier(NavigationBarModifier(title: title, showAuthBinding: showAuth, shareURL: shareURL))
    }
}
