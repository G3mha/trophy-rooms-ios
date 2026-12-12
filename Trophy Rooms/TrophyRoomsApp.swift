import SwiftUI

@main
struct TrophyRoomsApp: App {
    @StateObject private var authManager = AuthManager.shared
    @StateObject private var inlineAdminContext = InlineAdminContext()
    @StateObject private var adminPresentationContext = AdminPresentationContext()

    init() {
        assert(UIFont(name: Theme.displayFontName, size: 17) != nil, "ArchivoExpandedDisplay.ttf isn't registered in UIAppFonts")

        // Display font on every nav bar title (Apple still draws the bar)
        UINavigationBar.appearance().titleTextAttributes = [
            .font: Theme.displayUIFont(17),
            .foregroundColor: UIColor(Theme.text),
        ]
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: Theme.displayUIFont(32),
            .foregroundColor: UIColor(Theme.text),
        ]
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authManager)
                .environmentObject(inlineAdminContext)
                .environmentObject(adminPresentationContext)
                .onOpenURL { url in
                    AuthManager.shared.handleDeepLink(url)
                }
        }
    }
}
