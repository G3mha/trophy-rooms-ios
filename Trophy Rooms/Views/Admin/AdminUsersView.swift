import SharedAccount
import SwiftUI

struct AdminUsersView: View {
    @StateObject private var viewModel = AdminUsersViewModel()
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isLoading {
                CabinetLoadingView("Loading users")
            } else if let error = viewModel.errorMessage {
                ErrorStateView(error) {
                    Task { await viewModel.searchUsers(query: searchText) }
                }
            } else if viewModel.users.isEmpty {
                EmptyStateView(
                    icon: .users,
                    title: "No users found",
                    subtitle: searchText.isEmpty ? nil : "No users match “\(searchText)”."
                )
            } else {
                List {
                    Group {
                        Section {
                            ForEach(viewModel.users) { user in
                                UserRow(user: user, viewModel: viewModel)
                            }
                        }
                        // Its own section, like every other admin list's
                        if viewModel.hasMore {
                            Section {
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
                    }
                    .themedGroupedRows()
                }
                .listStyle(.insetGrouped)
                .themedGroupedList()
            }
        }
        .background(Theme.bg)
        .navigationTitle("Users & roles")
        // The system search field, like the other admin lists
        .searchable(text: $searchText, prompt: "Search by email or name")
        .errorToast($viewModel.actionError)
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
