import Foundation

/// Where a link goes. A game goes by its slug, never its title or an old family
/// id, optionally opened on a release and one of the viewer's runs of it.
enum Route: Hashable {
    case game(slug: String, releaseId: String? = nil, runId: String? = nil)
    case product(id: String)
    case dlc(id: String, releaseId: String? = nil)
    case user(id: String)
}
