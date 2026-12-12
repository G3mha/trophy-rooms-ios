import SwiftUI

/// The screen a Route opens
struct RouteView: View {
    let route: Route

    init(_ route: Route) {
        self.route = route
    }

    var body: some View {
        switch route {
        case let .game(slug, releaseId, runId):
            GameView(slug: slug, releaseId: releaseId, runId: runId)
        case let .dlc(id, _):
            // catalog-port: replaced in Task 7, whose DLC screen opens on the release
            DLCDetailView(dlcId: id)
        case let .user(id):
            UserProfileView(userId: id, userName: nil)
        case .product:
            // catalog-port: replaced in Task 6, which adds the product screen; nothing links here yet
            NotPortedView(title: "Product")
        }
    }
}

extension View {
    /// Opens every Route pushed on this NavigationStack. Put it on the stack's root view, once.
    func routeDestinations() -> some View {
        navigationDestination(for: Route.self) { RouteView($0) }
    }
}

/// catalog-port: where a link goes from a screen still on the old API, which
/// has no slug to open the new screen with. Each caller's own task points it
/// at Route, and Task 9 deletes this.
struct NotPortedView: View {
    let title: String

    var body: some View {
        EmptyStateView(
            icon: "hammer",
            title: title,
            subtitle: "This link opens once its screen moves to the new catalog."
        )
        .background(Theme.bg)
    }
}
