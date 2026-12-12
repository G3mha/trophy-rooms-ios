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
        case let .dlc(id, releaseId):
            DLCDetailView(dlcId: id, releaseId: releaseId)
        case let .user(id):
            UserProfileView(userId: id, userName: nil)
        case let .product(id):
            ProductView(productId: id)
        }
    }
}

extension View {
    /// Opens every Route pushed on this NavigationStack. Put it on the stack's root view, once.
    func routeDestinations() -> some View {
        navigationDestination(for: Route.self) { RouteView($0) }
    }
}
