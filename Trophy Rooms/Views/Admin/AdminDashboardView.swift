import SwiftUI

/// TRUSTED users curate games, lists, trophies, DLC and products; platforms
/// and users are ADMIN-only on the API, so they're hidden from TRUSTED.
struct AdminDashboardView: View {
    @EnvironmentObject private var adminViewModel: AdminViewModel

    var body: some View {
        List {
            Group {
                Section {
                    if adminViewModel.isAdmin {
                        NavigationLink {
                            AdminPlatformsView()
                        } label: {
                            AdminDashboardLabel("Platforms", icon: "gamecontroller")
                        }
                    }

                    NavigationLink {
                        AdminGamesView()
                    } label: {
                        AdminDashboardLabel("Games", icon: "square.grid.3x3")
                    }

                    NavigationLink {
                        AdminListsView()
                    } label: {
                        AdminDashboardLabel("Trophy lists", icon: "list.bullet.rectangle")
                    }

                    NavigationLink {
                        AdminTrophiesView()
                    } label: {
                        AdminDashboardLabel("Trophies", icon: "star")
                    }

                    NavigationLink {
                        AdminDLCsView()
                    } label: {
                        AdminDashboardLabel("DLC", icon: "puzzlepiece.extension")
                    }

                    NavigationLink {
                        AdminProductsView()
                    } label: {
                        AdminDashboardLabel("Products", icon: "shippingbox")
                    }
                } header: {
                    SectionLabel("Content management")
                }

                if adminViewModel.isAdmin {
                    Section {
                        NavigationLink {
                            AdminUsersView()
                        } label: {
                            AdminDashboardLabel("Users & roles", icon: "person.2")
                        }
                    } header: {
                        SectionLabel("User management")
                    }
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        .navigationTitle("Admin")
        .routeDestinations()
    }
}

/// A dashboard row: the icon in text2, as every icon is. Tinting the whole
/// List instead would pass the gray tint on to the screens it opens.
private struct AdminDashboardLabel: View {
    let title: String
    let icon: String

    init(_ title: String, icon: String) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(Theme.text2)
        }
    }
}

#Preview {
    NavigationStack {
        AdminDashboardView()
    }
    .environmentObject(AdminViewModel())
}
