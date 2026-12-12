import SwiftUI

struct AdminDashboardView: View {
    var body: some View {
        List {
            Group {
                Section {
                    NavigationLink {
                        AdminPlatformsView()
                    } label: {
                        Label("Platforms", systemImage: "gamecontroller")
                    }

                    NavigationLink {
                        AdminGamesView()
                    } label: {
                        Label("Games", systemImage: "square.grid.3x3")
                    }

                    NavigationLink {
                        AdminGameVersionsView()
                    } label: {
                        Label("Game versions", systemImage: "square.stack.3d.up")
                    }

                    NavigationLink {
                        AdminAchievementSetsView()
                    } label: {
                        Label("Trophy lists", systemImage: "list.bullet.rectangle")
                    }

                    NavigationLink {
                        AdminAchievementsView()
                    } label: {
                        Label("Trophies", systemImage: "star")
                    }

                    NavigationLink {
                        AdminDLCsView()
                    } label: {
                        Label("DLCs & expansions", systemImage: "puzzlepiece.extension")
                    }

                    NavigationLink {
                        AdminBundlesView()
                    } label: {
                        Label("Bundles", systemImage: "shippingbox")
                    }
                } header: {
                    SectionLabel("Content management")
                }

                Section {
                    NavigationLink {
                        AdminUsersView()
                    } label: {
                        Label("Users & roles", systemImage: "person.2")
                    }
                } header: {
                    SectionLabel("User management")
                }
            }
            .themedGroupedRows()
        }
        .themedGroupedList()
        // Row icons in text2, as every icon is
        .tint(Theme.text2)
        .navigationTitle("Admin")
    }
}

#Preview {
    NavigationStack {
        AdminDashboardView()
    }
}
