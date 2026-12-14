import SwiftUI
import PostHog

@main
struct TrophyRoomsApp: App {
    @StateObject private var authManager = AuthManager.shared
    @StateObject private var adminPresentationContext = AdminPresentationContext()

    init() {
        assert(UIFont(name: Theme.displayFontName, size: 17) != nil, "ArchivoExpandedDisplay.ttf isn't registered in UIAppFonts")

        // Usage events only (no session replay). The project token is public, like the web's
        let posthog = PostHogConfig(projectToken: "phc_CmWf7dmrKwS3mkNCtkm6XPGFWABm6pdFgJjV6uCndJVB")
        // SwiftUI screens would all be named after their hosting controller, so tabs name themselves
        posthog.captureScreenViews = false
        PostHogSDK.shared.setup(posthog)

        // Display font on every nav bar title (Apple still draws the bar)
        UINavigationBar.appearance().titleTextAttributes = [
            .font: Theme.displayUIFont(17),
            .foregroundColor: UIColor(Theme.text),
        ]
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: Theme.displayUIFont(32),
            .foregroundColor: UIColor(Theme.text),
        ]

        // A search field sits next to the system's full-size X while you type, which clears it too, so
        // the field's own small clear button goes. Setting `clearButtonMode` through appearance doesn't
        // stick; an empty clear icon (an appearance setting Apple supports) leaves no button to show
        for state in [UIControl.State.normal, .highlighted] {
            UISearchBar.appearance().setImage(UIImage(), for: .clear, state: state)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authManager)
                .environmentObject(adminPresentationContext)
                .onOpenURL { url in
                    AuthManager.shared.handleDeepLink(url)
                }
        }
    }
}
