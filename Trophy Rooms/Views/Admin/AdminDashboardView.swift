import SwiftUI

struct AdminDashboardView: View {
    var body: some View {
        List {
            Group {
                Section {
                    NavigationLink {
                        AdminPlatformsView()
                    } label: {
                        AdminDashboardLabel("Platforms", icon: "gamecontroller")
                    }

                    NavigationLink {
                        AdminGamesView()
                    } label: {
                        AdminDashboardLabel("Games", icon: "square.grid.3x3")
                    }

                    NavigationLink {
                        AdminGameVersionsView()
                    } label: {
                        AdminDashboardLabel("Game versions", icon: "square.stack.3d.up")
                    }

                    NavigationLink {
                        AdminAchievementSetsView()
                    } label: {
                        AdminDashboardLabel("Trophy lists", icon: "list.bullet.rectangle")
                    }

                    NavigationLink {
                        AdminAchievementsView()
                    } label: {
                        AdminDashboardLabel("Trophies", icon: "star")
                    }

                    NavigationLink {
                        AdminDLCsView()
                    } label: {
                        AdminDashboardLabel("DLCs & expansions", icon: "puzzlepiece.extension")
                    }

                    NavigationLink {
                        AdminBundlesView()
                    } label: {
                        AdminDashboardLabel("Bundles", icon: "shippingbox")
                    }
                } header: {
                    SectionLabel("Content management")
                }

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
            .themedGroupedRows()
        }
        .themedGroupedList()
        .navigationTitle("Admin")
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
}
