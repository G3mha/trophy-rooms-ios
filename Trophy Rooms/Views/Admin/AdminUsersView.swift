import SwiftUI

struct AdminUsersView: View {
    @StateObject private var viewModel = AdminUsersViewModel()
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.text2)
                TextField("Search users by email or name", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        Task {
                            await viewModel.searchUsers(query: searchText)
                        }
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.text2)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Theme.lineStrong, lineWidth: 1)
            )
            .padding()

            if viewModel.isLoading {
                CabinetLoadingView("Loading users...")
            } else if let error = viewModel.errorMessage {
                ErrorStateView(error) {
                    Task { await viewModel.searchUsers(query: searchText) }
                }
            } else if viewModel.users.isEmpty {
                EmptyStateView(
                    icon: "person.slash",
                    title: searchText.isEmpty ? "No users yet" : "No results",
                    subtitle: searchText.isEmpty ? nil : "No users found matching '\(searchText)'"
                )
            } else {
                List {
                    Group {
                        ForEach(viewModel.users) { user in
                            UserRow(user: user, viewModel: viewModel)
                        }
                        if viewModel.hasMore {
                            Button {
                                Task { await viewModel.loadMore() }
                            } label: {
                                if viewModel.isLoadingMore {
                                    ProgressView().frame(maxWidth: .infinity)
                                } else {
                                    Text("Load more").frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.secondary)
                            .disabled(viewModel.isLoadingMore)
                            .listRowBackground(Color.clear)
                        }
                    }
                    .themedGroupedRows()
                }
                .listStyle(.insetGrouped)
                .themedGroupedList()
            }
        }
        .background(Theme.bg)
        .navigationTitle("Users & roles")
        .adminAlert($viewModel.actionError)
        .task(id: searchText) {
            // Debounced; an empty search lists everyone, newest first
            if !searchText.isEmpty { try? await Task.sleep(for: .milliseconds(400)) }
            guard !Task.isCancelled else { return }
            await viewModel.searchUsers(query: searchText)
        }
    }
}

struct UserRow: View {
    let user: AdminData.User
    @ObservedObject var viewModel: AdminUsersViewModel
    @EnvironmentObject private var adminViewModel: AdminViewModel
    @State private var selectedRole: UserRole
    @State private var isUpdating = false
    @State private var suspending = false
    @State private var reason = ""

    init(user: AdminData.User, viewModel: AdminUsersViewModel) {
        self.user = user
        self.viewModel = viewModel
        _selectedRole = State(initialValue: user.role ?? .USER)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(user.name ?? user.email ?? "")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                if let email = user.email, user.name != nil {
                    Text(email)
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
                }
                if user.suspendedAt != nil {
                    Text(["Suspended", user.suspensionReason].compactMap { $0 }.joined(separator: ": "))
                        .font(.caption)
                        .foregroundStyle(Theme.destructive)
                }
            }

            Spacer()

            if isUpdating {
                ProgressView()
                    .scaleEffect(0.8)
            } else {
                Picker("Role", selection: $selectedRole) {
                    ForEach(UserRole.allCases, id: \.self) { role in
                        Text(role.displayName).tag(role)
                    }
                }
                .pickerStyle(.menu)
                // One tap here could take your own admin role away, with no one left to give it back
                .disabled(user.id == adminViewModel.currentUser?.id)
                .onChange(of: selectedRole) { _, newRole in
                    guard newRole != (user.role ?? .USER) else { return }
                    isUpdating = true
                    Task {
                        let success = await viewModel.setUserRole(userId: user.id, role: newRole)
                        DispatchQueue.main.async {
                            isUpdating = false
                            if !success {
                                selectedRole = user.role ?? .USER
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .swipeActions {
            // Suspending yourself would lock you out of the admin that lifts it
            if user.id != adminViewModel.currentUser?.id {
                if user.suspendedAt != nil {
                    Button("Unsuspend") { Task { await viewModel.setSuspended(false, userId: user.id) } }
                        .tint(Theme.text3)
                } else {
                    Button("Suspend") { suspending = true }
                        .tint(Theme.destructive)
                }
            }
        }
        .alert("Suspend \(user.name ?? user.email ?? "this person")?", isPresented: $suspending) {
            TextField("Reason (optional)", text: $reason)
            Button("Cancel", role: .cancel) { reason = "" }
            Button("Suspend", role: .destructive) {
                let given = reason
                reason = ""
                Task { await viewModel.setSuspended(true, userId: user.id, reason: given) }
            }
        } message: {
            Text("They can’t write anything and see a notice until you unsuspend them.")
        }
    }
}

#Preview {
    NavigationStack {
        AdminUsersView()
    }
    .environmentObject(AdminViewModel())
}
