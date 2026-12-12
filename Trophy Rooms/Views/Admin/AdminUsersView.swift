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
                        viewModel.users = []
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
                if searchText.isEmpty {
                    EmptyStateView(
                        icon: "person.2",
                        title: "Search users",
                        subtitle: "Enter a search term to find users"
                    )
                } else {
                    EmptyStateView(
                        icon: "person.slash",
                        title: "No results",
                        subtitle: "No users found matching '\(searchText)'"
                    )
                }
            } else {
                List {
                    ForEach(viewModel.filteredUsers) { user in
                        UserRow(user: user, viewModel: viewModel)
                    }
                    .themedGroupedRows()
                }
                .listStyle(.insetGrouped)
                .themedGroupedList()
            }
        }
        .background(Theme.bg)
        .navigationTitle("Users & roles")
        .onChange(of: searchText) { _, newValue in
            // Debounce search
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                if searchText == newValue && !newValue.isEmpty {
                    await viewModel.searchUsers(query: newValue)
                }
            }
        }
    }
}

struct UserRow: View {
    let user: AdminUser
    @ObservedObject var viewModel: AdminUsersViewModel
    @State private var selectedRole: UserRole
    @State private var isUpdating = false

    init(user: AdminUser, viewModel: AdminUsersViewModel) {
        self.user = user
        self.viewModel = viewModel
        _selectedRole = State(initialValue: user.role)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(user.name ?? user.email)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                if user.name != nil {
                    Text(user.email)
                        .font(.caption)
                        .foregroundStyle(Theme.text2)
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
                .onChange(of: selectedRole) { _, newRole in
                    guard newRole != user.role else { return }
                    isUpdating = true
                    Task {
                        let success = await viewModel.setUserRole(userId: user.id, role: newRole)
                        DispatchQueue.main.async {
                            isUpdating = false
                            if !success {
                                selectedRole = user.role
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        AdminUsersView()
    }
}
